import { fetchPaged } from "./paginator.ts";
import { localDate, locationMatches } from "./utils.ts";
import type { LocationRow, RouteCandidate, StopRow, TripRow } from "./types.ts";

export type CandidateData = { trips: TripRow[]; stops: StopRow[]; locations: LocationRow[] };

async function findLocations(db: any, query: string): Promise<LocationRow[]> {
  const escaped = query.replace(/[\\%_]/g, "\\$&");
  const byName = (f: number, t: number) => db.from("locations").select("id,name,city").ilike("name", escaped).range(f, t);
  const byCity = (f: number, t: number) => db.from("locations").select("id,name,city").ilike("city", escaped).range(f, t);
  const [names, cities] = await Promise.all([fetchPaged<LocationRow>(byName), fetchPaged<LocationRow>(byCity)]);
  return [...new Map([...names, ...cities].map((location) => [location.id, location])).values()];
}

async function findMatchingStops(db: any, fromIds: string[], toIds: string[]) {
  const select = "id,trip_id,location_id,stop_order,arrives_at,departs_at";
  const pickupQuery = (f: number, t: number) => db.from("trip_stops").select(select).in("location_id", fromIds).range(f, t);
  const dropoffQuery = (f: number, t: number) => db.from("trip_stops").select(select).in("location_id", toIds).range(f, t);
  const [pickupStops, dropoffStops] = await Promise.all([
    fetchPaged<StopRow>(pickupQuery), fetchPaged<StopRow>(dropoffQuery),
  ]);
  return { pickupStops, dropoffStops };
}

function findSharedTripIds(pickups: StopRow[], dropoffs: StopRow[]): string[] {
  const dropoffTripIds = new Set(dropoffs.map((stop) => stop.trip_id));
  return [...new Set(pickups.map((stop) => stop.trip_id).filter((id) => dropoffTripIds.has(id)))];
}

async function loadCandidateData(db: any, tripIds: string[]): Promise<CandidateData> {
  const tripQuery = (f: number, t: number) => db.from("trips")
    .select("id,operator_id,vehicle_id,origin,destination,departs_at,arrives_at,status").in("id", tripIds).range(f, t);
  const stopQuery = (f: number, t: number) => db.from("trip_stops")
    .select("id,trip_id,location_id,stop_order,arrives_at,departs_at").in("trip_id", tripIds).range(f, t);
  const [allTrips, allStops] = await Promise.all([
    fetchPaged<TripRow>(tripQuery), fetchPaged<StopRow>(stopQuery),
  ]);
  const trips = allTrips.filter((trip) => trip.status === "scheduled");
  if (trips.length === 0) return { trips, stops: [], locations: [] };
  const tripSet = new Set(trips.map((trip) => trip.id));
  const stops = allStops.filter((stop) => tripSet.has(stop.trip_id));
  const locationIds = [...new Set(stops.map((stop) => stop.location_id))];
  if (locationIds.length === 0) return { trips, stops, locations: [] };
  const locationQuery = (f: number, t: number) => db.from("locations").select("id,name,city").in("id", locationIds).range(f, t);
  const locations = await fetchPaged<LocationRow>(locationQuery);
  return { trips, stops, locations };
}

function groupStopsByTrip(stops: StopRow[]): Map<string, StopRow[]> {
  const grouped = new Map<string, StopRow[]>();
  for (const stop of stops) {
    const tripStops = grouped.get(stop.trip_id) ?? [];
    tripStops.push(stop);
    grouped.set(stop.trip_id, tripStops);
  }
  for (const tripStops of grouped.values()) tripStops.sort((a, b) => a.stop_order - b.stop_order);
  return grouped;
}

function pickupMatchesDate(stop: StopRow, trip: TripRow, date: string, timeZone: string, now: number): string | null {
  const pickupAt = stop.departs_at ?? stop.arrives_at ?? trip.departs_at;
  if (new Date(pickupAt).getTime() <= now || localDate(pickupAt, timeZone) !== date) return null;
  return pickupAt;
}

function appendDropoffs(
  result: RouteCandidate[], trip: TripRow, stops: StopRow[], pickupIndex: number,
  pickup: StopRow, pickupAt: string, locations: Map<string, LocationRow>, to: string,
): void {
  for (let index = pickupIndex + 1; index < stops.length; index += 1) {
    const dropoff = stops[index];
    const location = locations.get(dropoff.location_id);
    if (location && locationMatches(location, to)) result.push({ trip, pickup, dropoff, pickupAt });
  }
}

function candidatesForTrip(
  trip: TripRow, stops: StopRow[], locations: Map<string, LocationRow>,
  from: string, to: string, date: string, timeZone: string, now: number,
): RouteCandidate[] {
  const matches: RouteCandidate[] = [];
  for (let index = 0; index < stops.length - 1; index += 1) {
    const pickup = stops[index];
    const location = locations.get(pickup.location_id);
    if (!location || !locationMatches(location, from)) continue;
    const pickupAt = pickupMatchesDate(pickup, trip, date, timeZone, now);
    if (pickupAt) appendDropoffs(matches, trip, stops, index, pickup, pickupAt, locations, to);
  }
  return matches;
}

export function buildRouteCandidates(
  data: CandidateData, from: string, to: string, date: string, timeZone: string, now = Date.now(),
): RouteCandidate[] {
  const tripById = new Map(data.trips.map((trip) => [trip.id, trip]));
  const locations = new Map(data.locations.map((location) => [location.id, location]));
  const groupedStops = groupStopsByTrip(data.stops);
  const candidates = [...groupedStops].flatMap(([id, stops]) => {
    const trip = tripById.get(id);
    return trip ? candidatesForTrip(trip, stops, locations, from, to, date, timeZone, now) : [];
  });
  return candidates.sort((a, b) => new Date(a.pickupAt).getTime() - new Date(b.pickupAt).getTime());
}

export async function findRouteCandidates(
  db: any, from: string, to: string, date: string, timeZone: string,
): Promise<RouteCandidate[]> {
  const [fromLocations, toLocations] = await Promise.all([findLocations(db, from), findLocations(db, to)]);
  if (fromLocations.length === 0 || toLocations.length === 0) return [];
  const matched = await findMatchingStops(db, fromLocations.map((row) => row.id), toLocations.map((row) => row.id));
  const tripIds = findSharedTripIds(matched.pickupStops, matched.dropoffStops);
  if (tripIds.length === 0) return [];
  const data = await loadCandidateData(db, tripIds);
  return buildRouteCandidates(data, from, to, date, timeZone);
}
