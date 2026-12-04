import { passengerSeatCodes } from "../_shared/seat-layout.ts";
import { dateInTimeZone, isOperatingOnDate } from "../_shared/recurrence.ts";
import type {
  BookingSeatRow,
  FareRow,
  SeatLayoutRow,
  SeatStatus,
  TripRow,
  TripSegmentRow,
  VehicleRow,
  VehicleSeatLayout,
  VehicleSeatLayoutReader,
} from "./types.ts";

async function findVehicle(db: any, vehicleId: string): Promise<VehicleRow | null> {
  const { data, error } = await db.from("vehicles")
    .select("id,plate_no,seat_count").eq("id", vehicleId).maybeSingle();
  if (error) throw error;
  return data;
}

async function findTrip(db: any, vehicleId: string, tripId: string): Promise<TripRow | null> {
  const { data, error } = await db.from("trips")
    .select("id,vehicle_id,departs_at,operating_days,service_start_date,service_end_date,time_zone")
    .eq("id", tripId).eq("vehicle_id", vehicleId).maybeSingle();
  if (error) throw error;
  return data;
}

async function findSeatLayout(db: any, seatCount: number): Promise<SeatLayoutRow | null> {
  const { data, error } = await db.from("vehicle_layouts")
    .select("seat_count,seat_rows").eq("seat_count", seatCount).maybeSingle();
  if (error) throw error;
  return data;
}

async function loadTripRangeRows(db: any, tripId: string, from: number, to: number, serviceDate: string) {
  const segmentsQuery = db.from("trip_segments")
    .select("segment_no,from_stop_order,to_stop_order").eq("trip_id", tripId)
    .gte("segment_no", from).lt("segment_no", to);
  // Active rows reserve the seat on each segment they cover.
  const bookingsQuery = db.from("booking_seats").select("seat_code")
    .eq("trip_id", tripId).eq("service_date", serviceDate)
    .gte("segment_no", from).lt("segment_no", to).eq("active", true);
  // Fare lookup uses the exact stop pair, not component-leg totals.
  const faresQuery = db.from("trip_seat_fares").select("seat_code,price")
    .eq("trip_id", tripId).eq("from_stop_order", from).eq("to_stop_order", to);
  const [segmentsResult, bookingsResult, faresResult] = await Promise.all([
    segmentsQuery, bookingsQuery, faresQuery,
  ]);
  if (segmentsResult.error) throw segmentsResult.error;
  if (bookingsResult.error) throw bookingsResult.error;
  if (faresResult.error) throw faresResult.error;
  return {
    segments: segmentsResult.data as TripSegmentRow[],
    bookings: bookingsResult.data as BookingSeatRow[],
    fares: faresResult.data as FareRow[],
  };
}

function indexSeatFares(fares: FareRow[]): Map<string, number> {
  return new Map(fares.map((fare) => [fare.seat_code, Number(fare.price)]));
}

// Any active booking in the selected range makes that seat unavailable.
export function buildConsolidatedSeatStatuses(
  seatRows: unknown, bookings: BookingSeatRow[], fares: FareRow[],
): SeatStatus[] {
  const bookedSeats = new Set(bookings.map((booking) => booking.seat_code));
  const faresBySeat = indexSeatFares(fares);
  return passengerSeatCodes(seatRows).map((seatCode) => ({
    seat_code: seatCode, booked: bookedSeats.has(seatCode),
    total_price: faresBySeat.get(seatCode) ?? null,
  }));
}

function isCompleteSegmentRange(segments: TripSegmentRow[], from: number, to: number): boolean {
  return segments.length === to - from;
}

function createVehicleSeatLayout(
  vehicle: VehicleRow, tripId: string, from: number, to: number,
  layout: SeatLayoutRow, bookings: BookingSeatRow[], fares: FareRow[],
): VehicleSeatLayout {
  return {
    trip_id: tripId, vehicle_id: vehicle.id, plate_no: vehicle.plate_no,
    seat_count: layout.seat_count, seat_rows: layout.seat_rows,
    from_stop_order: from, to_stop_order: to,
    seats: buildConsolidatedSeatStatuses(layout.seat_rows, bookings, fares),
  };
}

export class VehicleSeatLayoutService implements VehicleSeatLayoutReader {
  constructor(private readonly db: any) {}

  async get(vehicleId: string, tripId: string, from: number, to: number, serviceDate: string): Promise<VehicleSeatLayout | null> {
    const [vehicle, trip] = await Promise.all([
      findVehicle(this.db, vehicleId), findTrip(this.db, vehicleId, tripId),
    ]);
    if (!vehicle || !trip) return null;
    if (trip.operating_days === null) {
      if (!trip.departs_at || dateInTimeZone(trip.departs_at, trip.time_zone) !== serviceDate) return null;
    } else if (!isOperatingOnDate(trip, serviceDate)) return null;
    const layout = await findSeatLayout(this.db, vehicle.seat_count);
    if (!layout) return null;
    const { segments, bookings, fares } = await loadTripRangeRows(this.db, tripId, from, to, serviceDate);
    if (!isCompleteSegmentRange(segments, from, to)) return null;
    return createVehicleSeatLayout(vehicle, tripId, from, to, layout, bookings, fares);
  }
}
