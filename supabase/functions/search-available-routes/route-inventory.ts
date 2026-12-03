import { fetchPaged } from "./paginator.ts";
import { seatCodes } from "./utils.ts";
import type {
  FareRow, LayoutRow, OperatorRow, ReservationRow, RouteCandidate, RouteInventory, RouteResult,
  SegmentRow, VehicleRow,
} from "./types.ts";

function addNestedValue<K, V>(map: Map<K, Map<number, Map<string, V>>>, key: K, segment: number, seat: string, value: V): void {
  let bySegment = map.get(key);
  if (!bySegment) { bySegment = new Map(); map.set(key, bySegment); }
  let bySeat = bySegment.get(segment);
  if (!bySeat) { bySeat = new Map(); bySegment.set(segment, bySeat); }
  bySeat.set(seat, value);
}

async function loadVehicles(db: any, candidates: RouteCandidate[]): Promise<VehicleRow[]> {
  const ids = [...new Set(candidates.map((candidate) => candidate.trip.vehicle_id))];
  const query = (f: number, t: number) => db.from("vehicles").select("id,plate_no,seat_count").in("id", ids).range(f, t);
  return fetchPaged<VehicleRow>(query);
}

async function loadOperators(db: any, candidates: RouteCandidate[]): Promise<OperatorRow[]> {
  const ids = [...new Set(candidates.map((candidate) => candidate.trip.operator_id))];
  const query = (f: number, t: number) => db.from("operators").select("id,name").in("id", ids).range(f, t);
  return fetchPaged<OperatorRow>(query);
}

async function loadLayouts(db: any, vehicles: VehicleRow[]): Promise<LayoutRow[]> {
  const capacities = [...new Set(vehicles.map((vehicle) => vehicle.seat_count))];
  if (capacities.length === 0) return [];
  const query = (f: number, t: number) => db.from("vehicle_layouts").select("seat_count,seat_rows").in("seat_count", capacities).range(f, t);
  return fetchPaged<LayoutRow>(query);
}

async function loadInventoryRows(db: any, tripIds: string[]) {
  const segments = (f: number, t: number) => db.from("trip_segments").select("trip_id,segment_no").in("trip_id", tripIds).range(f, t);
  const fares = (f: number, t: number) => db.from("trip_seat_fares").select("trip_id,segment_no,seat_code,price").in("trip_id", tripIds).range(f, t);
  const reservations = (f: number, t: number) => db.from("booking_seats").select("trip_id,segment_no,seat_code,active").in("trip_id", tripIds).range(f, t);
  return Promise.all([
    fetchPaged<SegmentRow>(segments), fetchPaged<FareRow>(fares), fetchPaged<ReservationRow>(reservations),
  ]);
}

function indexSegments(rows: SegmentRow[]): Map<string, Set<number>> {
  const indexed = new Map<string, Set<number>>();
  for (const row of rows) {
    const segments = indexed.get(row.trip_id) ?? new Set<number>();
    segments.add(row.segment_no);
    indexed.set(row.trip_id, segments);
  }
  return indexed;
}

function indexFares(rows: FareRow[]): RouteInventory["faresByTrip"] {
  const indexed: RouteInventory["faresByTrip"] = new Map();
  for (const row of rows) addNestedValue(indexed, row.trip_id, row.segment_no, row.seat_code, Number(row.price));
  return indexed;
}

function indexReservations(rows: ReservationRow[]): RouteInventory["reservationsByTrip"] {
  const indexed: RouteInventory["reservationsByTrip"] = new Map();
  for (const row of rows) if (row.active) addNestedValue(indexed, row.trip_id, row.segment_no, row.seat_code, true);
  return indexed;
}

export async function loadRouteInventory(db: any, candidates: RouteCandidate[]): Promise<RouteInventory> {
  const tripIds = [...new Set(candidates.map((candidate) => candidate.trip.id))];
  const vehicles = await loadVehicles(db, candidates);
  if (vehicles.length === 0) return emptyRouteInventory();
  const [operators, layouts, rows] = await Promise.all([
    loadOperators(db, candidates), loadLayouts(db, vehicles), loadInventoryRows(db, tripIds),
  ]);
  const [segments, fares, reservations] = rows;
  return {
    operatorsById: new Map(operators.map((operator) => [operator.id, operator])),
    vehiclesById: new Map(vehicles.map((vehicle) => [vehicle.id, vehicle])),
    layoutsByCapacity: new Map(layouts.map((layout) => [layout.seat_count, layout])),
    segmentsByTrip: indexSegments(segments),
    faresByTrip: indexFares(fares),
    reservationsByTrip: indexReservations(reservations),
  };
}

function emptyRouteInventory(): RouteInventory {
  return {
    operatorsById: new Map(), vehiclesById: new Map(), layoutsByCapacity: new Map(), segmentsByTrip: new Map(),
    faresByTrip: new Map(), reservationsByTrip: new Map(),
  };
}

export function countAvailableSeats(candidate: RouteCandidate, inventory: RouteInventory): number {
  const vehicle = inventory.vehiclesById.get(candidate.trip.vehicle_id);
  const layout = vehicle && inventory.layoutsByCapacity.get(vehicle.seat_count);
  if (!vehicle || !layout) return 0;
  const segments = inventory.segmentsByTrip.get(candidate.trip.id) ?? new Set<number>();
  const fares = inventory.faresByTrip.get(candidate.trip.id);
  const reservations = inventory.reservationsByTrip.get(candidate.trip.id);
  return seatCodes(layout).filter((seat) => seatIsAvailable(candidate, seat, segments, fares, reservations)).length;
}

function seatIsAvailable(
  candidate: RouteCandidate, seat: string, segments: Set<number>,
  fares: Map<number, Map<string, number>> | undefined,
  reservations: Map<number, Map<string, boolean>> | undefined,
): boolean {
  for (let number = candidate.pickup.stop_order; number < candidate.dropoff.stop_order; number += 1) {
    if (!segments.has(number) || reservations?.get(number)?.has(seat)) return false;
    if (!fares?.get(number)?.has(seat)) return false;
  }
  return true;
}

function createRouteResult(candidate: RouteCandidate, inventory: RouteInventory, minSeats: number): RouteResult | null {
  const vehicle = inventory.vehiclesById.get(candidate.trip.vehicle_id);
  if (!vehicle) return null;
  const availableSeatCount = countAvailableSeats(candidate, inventory);
  if (availableSeatCount < minSeats) return null;
  return {
    trip_id: candidate.trip.id, operator_id: candidate.trip.operator_id,
    operator_name: inventory.operatorsById.get(candidate.trip.operator_id)?.name ?? "",
    vehicle_id: candidate.trip.vehicle_id, vehicle_name: vehicle.plate_no, plate_no: vehicle.plate_no,
    trip_origin: candidate.trip.origin, trip_destination: candidate.trip.destination,
    trip_departs_at: candidate.trip.departs_at, trip_arrives_at: candidate.trip.arrives_at,
    pickup_stop_id: candidate.pickup.id, available_seat_count: availableSeatCount,
  };
}

export function buildRouteResults(
  candidates: RouteCandidate[], inventory: RouteInventory, minSeats: number,
): RouteResult[] {
  return candidates.map((candidate) => createRouteResult(candidate, inventory, minSeats))
    .filter((result): result is RouteResult => result !== null);
}
