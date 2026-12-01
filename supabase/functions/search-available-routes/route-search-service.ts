import { fetchPaged } from "./paginator.ts";
import { localDate, locationMatches, seatCodes } from "./utils.ts";
import type {
  FareRow,
  LayoutRow,
  LocationRow,
  ReservationRow,
  SearchInput,
  SeatOption,
  SegmentRow,
  StopRow,
  TripRow,
  VehicleRow,
  RouteResult,
} from "./types.ts";

function addNestedValue<K, V>(map: Map<K, Map<number, Map<string, V>>>, key: K, segment: number, seat: string, value: V) {
  let bySegment = map.get(key);
  if (!bySegment) { bySegment = new Map(); map.set(key, bySegment); }
  let bySeat = bySegment.get(segment);
  if (!bySeat) { bySeat = new Map(); bySegment.set(segment, bySeat); }
  bySeat.set(seat, value);
}

export class RouteSearchService {
  constructor(private readonly db: any) {}

  async search(input: SearchInput): Promise<RouteResult[]> {
    const from = typeof input.from === "string" ? input.from.trim() : "";
    const to = typeof input.to === "string" ? input.to.trim() : "";
    const travelDate = typeof input.travelDate === "string" ? input.travelDate : "";
    const minSeats = input.minSeats === undefined ? 1 : Number(input.minSeats);
    const timeZone = typeof input.timeZone === "string" && input.timeZone.trim() ? input.timeZone.trim() : "Asia/Kolkata";

    const findLocations = async (query: string): Promise<LocationRow[]> => {
      const [byName, byCity] = await Promise.all([
        fetchPaged<LocationRow>((f, t) => this.db.from("locations").select("id,name,city").ilike("name", query.replace(/[\\%_]/g, "\\$&")).range(f, t)),
        fetchPaged<LocationRow>((f, t) => this.db.from("locations").select("id,name,city").ilike("city", query.replace(/[\\%_]/g, "\\$&")).range(f, t)),
      ]);
      return [...new Map([...byName, ...byCity].map((l) => [l.id, l])).values()];
    };

    const [fromLocations, toLocations] = await Promise.all([findLocations(from), findLocations(to)]);
    if (fromLocations.length === 0 || toLocations.length === 0) return [];

    const [pickupStops, dropoffStops] = await Promise.all([
      fetchPaged<StopRow>((f, t) => this.db.from("trip_stops").select("id,trip_id,location_id,stop_order,arrives_at,departs_at").in("location_id", fromLocations.map((l) => l.id)).range(f, t)),
      fetchPaged<StopRow>((f, t) => this.db.from("trip_stops").select("id,trip_id,location_id,stop_order,arrives_at,departs_at").in("location_id", toLocations.map((l) => l.id)).range(f, t)),
    ]);
    const dropoffTripIds = new Set(dropoffStops.map((s) => s.trip_id));
    const candidateTripIds = [...new Set(pickupStops.map((s) => s.trip_id).filter((id) => dropoffTripIds.has(id)))];
    if (candidateTripIds.length === 0) return [];

    const [trips, stops] = await Promise.all([
      fetchPaged<TripRow>((f, t) => this.db.from("trips").select("id,operator_id,vehicle_id,origin,destination,departs_at,arrives_at,status").in("id", candidateTripIds).range(f, t)),
      fetchPaged<StopRow>((f, t) => this.db.from("trip_stops").select("id,trip_id,location_id,stop_order,arrives_at,departs_at").in("trip_id", candidateTripIds).range(f, t)),
    ]);
    const scheduledTrips = trips.filter((t) => t.status === "scheduled");
    const scheduledTripIds = new Set(scheduledTrips.map((t) => t.id));
    const relevantStops = stops.filter((s) => scheduledTripIds.has(s.trip_id));
    const relevantLocationIds = [...new Set(relevantStops.map((s) => s.location_id))];
    const locations = await fetchPaged<LocationRow>((f, t) => this.db.from("locations").select("id,name,city").in("id", relevantLocationIds).range(f, t));
    const locationById = new Map(locations.map((l) => [l.id, l]));
    const tripsById = new Map(scheduledTrips.map((t) => [t.id, t]));
    const stopsByTrip = new Map<string, StopRow[]>();
    for (const stop of relevantStops) {
      const arr = stopsByTrip.get(stop.trip_id) ?? [];
      arr.push(stop);
      stopsByTrip.set(stop.trip_id, arr);
    }
    for (const arr of stopsByTrip.values()) arr.sort((a, b) => a.stop_order - b.stop_order);

    type Candidate = { trip: TripRow; pickup: StopRow; dropoff: StopRow; pickupLocation: LocationRow; dropoffLocation: LocationRow; pickupAt: string; dropoffAt: string };
    const routeCandidates: Candidate[] = [];
    const now = Date.now();
    for (const [tripId, routeStops] of stopsByTrip) {
      const trip = tripsById.get(tripId);
      if (!trip) continue;
      for (let pi = 0; pi < routeStops.length - 1; pi += 1) {
        const pickup = routeStops[pi];
        const pickupLocation = locationById.get(pickup.location_id);
        if (!pickupLocation || !locationMatches(pickupLocation, from)) continue;
        const pickupAt = pickup.departs_at ?? pickup.arrives_at ?? trip.departs_at;
        if (new Date(pickupAt).getTime() <= now || localDate(pickupAt, timeZone) !== travelDate) continue;
        for (let di = pi + 1; di < routeStops.length; di += 1) {
          const dropoff = routeStops[di];
          const dropoffLocation = locationById.get(dropoff.location_id);
          if (!dropoffLocation || !locationMatches(dropoffLocation, to)) continue;
          const dropoffAt = dropoff.arrives_at ?? dropoff.departs_at ?? trip.arrives_at;
          routeCandidates.push({ trip, pickup, dropoff, pickupLocation, dropoffLocation, pickupAt, dropoffAt });
        }
      }
    }
    if (routeCandidates.length === 0) return [];

    const routeTripIds = [...new Set(routeCandidates.map((r) => r.trip.id))];
    const vehicles = await fetchPaged<VehicleRow>((f, t) => this.db.from("vehicles").select("id,plate_no,seat_count").in("id", [...new Set(routeCandidates.map((r) => r.trip.vehicle_id))]).range(f, t));
    const vehicleById = new Map(vehicles.map((v) => [v.id, v]));
    if (vehicles.length === 0) return [];
    const layouts = await fetchPaged<LayoutRow>((f, t) => this.db.from("vehicle_layouts").select("seat_count,seat_rows").in("seat_count", [...new Set(vehicles.map((v) => v.seat_count))]).range(f, t));
    const layoutByCapacity = new Map(layouts.map((l) => [l.seat_count, l]));

    const [segments, fares, reservations] = await Promise.all([
      fetchPaged<SegmentRow>((f, t) => this.db.from("trip_segments").select("trip_id,segment_no").in("trip_id", routeTripIds).range(f, t)),
      fetchPaged<FareRow>((f, t) => this.db.from("trip_seat_fares").select("trip_id,segment_no,seat_code,price").in("trip_id", routeTripIds).range(f, t)),
      fetchPaged<ReservationRow>((f, t) => this.db.from("booking_seats").select("trip_id,segment_no,seat_code,active").in("trip_id", routeTripIds).range(f, t)),
    ]);

    const segmentsByTrip = new Map<string, Set<number>>();
    for (const seg of segments) {
      const set = segmentsByTrip.get(seg.trip_id) ?? new Set<number>();
      set.add(seg.segment_no);
      segmentsByTrip.set(seg.trip_id, set);
    }
    const faresByTrip = new Map<string, Map<number, Map<string, number>>>();
    for (const fare of fares) addNestedValue(faresByTrip, fare.trip_id, fare.segment_no, fare.seat_code, Number(fare.price));
    const reservedByTrip = new Map<string, Map<number, Map<string, boolean>>>();
    for (const res of reservations) if (res.active) addNestedValue(reservedByTrip, res.trip_id, res.segment_no, res.seat_code, true);

    const routes: RouteResult[] = [];
    for (const route of routeCandidates) {
      const vehicle = vehicleById.get(route.trip.vehicle_id);
      if (!vehicle) continue;
      const routeSegments = segmentsByTrip.get(route.trip.id) ?? new Set<number>();
      const routeSeatFares = faresByTrip.get(route.trip.id);
      const routeReservations = reservedByTrip.get(route.trip.id);
      const availableSeats: SeatOption[] = [];
      for (const seatCode of seatCodes(layoutByCapacity.get(vehicle.seat_count))) {
        let totalPrice = 0;
        let fareConfigured = true;
        let seatAvailable = true;
        for (let segNo = route.pickup.stop_order; segNo < route.dropoff.stop_order; segNo += 1) {
          if (!routeSegments.has(segNo)) { fareConfigured = false; break; }
          if (routeReservations?.get(segNo)?.has(seatCode)) { seatAvailable = false; break; }
          const price = routeSeatFares?.get(segNo)?.get(seatCode);
          if (price === undefined) { fareConfigured = false; break; }
          totalPrice += price;
        }
        if (fareConfigured && seatAvailable) availableSeats.push({ seat_code: seatCode, total_price: Number(totalPrice.toFixed(2)) });
      }
      if (availableSeats.length < minSeats) continue;
      routes.push({
        trip_id: route.trip.id,
        operator_id: route.trip.operator_id,
        vehicle_id: route.trip.vehicle_id,
        plate_no: vehicle.plate_no,
        trip_origin: route.trip.origin,
        trip_destination: route.trip.destination,
        trip_departs_at: route.trip.departs_at,
        trip_arrives_at: route.trip.arrives_at,
        pickup_stop_id: route.pickup.id,
        pickup_point: route.pickupLocation.name,
        pickup_city: route.pickupLocation.city,
        pickup_order: route.pickup.stop_order,
        pickup_at: route.pickupAt,
        dropoff_stop_id: route.dropoff.id,
        dropoff_point: route.dropoffLocation.name,
        dropoff_city: route.dropoffLocation.city,
        dropoff_order: route.dropoff.stop_order,
        dropoff_at: route.dropoffAt,
        available_seat_count: availableSeats.length,
        available_seats: availableSeats,
      });
    }
    routes.sort((a, b) => new Date(a.pickup_at).getTime() - new Date(b.pickup_at).getTime());
    return routes;
  }
}
