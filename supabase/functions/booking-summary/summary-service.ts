import { isOperatingOnDate, localDateTimeToIso } from "../_shared/recurrence.ts";
import { passengerSeatCodes } from "../_shared/seat-layout.ts";
import { readBookingHoldMinutes } from "../_shared/booking-hold.ts";
import {
  SummaryError,
  type BookingSummary,
  type BookingSummaryInput,
  type BookingSummaryReader,
} from "./types.ts";

type StopRow = {
  id: string;
  stop_order: number;
  location_id: string;
  arrives_at: string | null;
  departs_at: string | null;
  arrives_time: string | null;
  departs_time: string | null;
  location: { name: string } | null;
};

const MINUTE_MS = 60_000;
const DAY_MS = 24 * 60 * MINUTE_MS;

function must<T>(result: { data: T | null; error: unknown }): T | null {
  if (result.error) throw result.error;
  return result.data;
}

/** The moment a passenger boards (depart) or alights (arrive) at a stop. */
function stopMoment(
  stop: StopRow,
  mode: "depart" | "arrive",
  serviceDate: string,
  timeZone: string,
): string | null {
  const stamp =
    mode === "depart"
      ? (stop.departs_at ?? stop.arrives_at)
      : (stop.arrives_at ?? stop.departs_at);
  if (stamp) return new Date(stamp).toISOString();
  const time =
    mode === "depart"
      ? (stop.departs_time ?? stop.arrives_time)
      : (stop.arrives_time ?? stop.departs_time);
  return time ? localDateTimeToIso(serviceDate, time, timeZone) : null;
}

function sortSeatCodes(codes: string[]): string[] {
  return [...codes].sort((a, b) => a.localeCompare(b, undefined, { numeric: true }));
}

/**
 * Builds the pre-payment summary for a seat selection. It applies the same
 * rules as the booking RPC so a summary that loads can be booked, but it
 * reserves nothing and reads no stored customer data.
 */
export class BookingSummaryService implements BookingSummaryReader {
  constructor(private readonly db: any) {}

  async get(input: BookingSummaryInput): Promise<BookingSummary> {
    const codes = sortSeatCodes(input.seat_codes);
    if (new Set(codes).size !== codes.length)
      throw new SummaryError(400, "Duplicate seats selected.");

    const trip = must(
      await this.db
        .from("trips")
        .select("id,operator_id,vehicle_id,status,operating_days,time_zone")
        .eq("id", input.trip_id)
        .maybeSingle(),
    );
    if (!trip) throw new SummaryError(404, "Trip not found.");
    if (trip.status !== "scheduled")
      throw new SummaryError(409, "This trip is not open for booking.");
    if (!isOperatingOnDate(trip, input.travel_date))
      throw new SummaryError(409, "This trip does not operate on the selected date.");

    const [stops, points, operator, vehicle] = await Promise.all([
      this.db
        .from("trip_stops")
        .select(
          "id,stop_order,location_id,arrives_at,departs_at,arrives_time,departs_time,location:locations(name)",
        )
        .eq("trip_id", trip.id)
        .in("id", [input.pickup_stop_id, input.dropoff_stop_id]),
      this.db
        .from("location_points")
        .select("id,location_id,point_type,name,is_active")
        .in("id", [input.pickup_point_id, input.dropoff_point_id]),
      this.db.from("operators").select("owner_id").eq("id", trip.operator_id).maybeSingle(),
      this.db
        .from("vehicles")
        .select("plate_no,vehicle_layout_id")
        .eq("id", trip.vehicle_id)
        .maybeSingle(),
    ]);

    const stopRows = (must(stops) ?? []) as StopRow[];
    const from = stopRows.find((stop) => stop.id === input.pickup_stop_id);
    const to = stopRows.find((stop) => stop.id === input.dropoff_stop_id);
    if (!from) throw new SummaryError(400, "Invalid pickup stop.");
    if (!to || to.stop_order <= from.stop_order)
      throw new SummaryError(400, "Invalid drop-off stop.");

    const pointRows = (must(points) ?? []) as {
      id: string;
      location_id: string;
      point_type: string;
      name: string;
      is_active: boolean;
    }[];
    const pickup = pointRows.find((point) => point.id === input.pickup_point_id);
    const dropoff = pointRows.find((point) => point.id === input.dropoff_point_id);
    if (
      !pickup?.is_active ||
      pickup.location_id !== from.location_id ||
      !["pickup", "both"].includes(pickup.point_type)
    )
      throw new SummaryError(400, "Invalid pickup point for the selected origin.");
    if (
      !dropoff?.is_active ||
      dropoff.location_id !== to.location_id ||
      !["dropoff", "both"].includes(dropoff.point_type)
    )
      throw new SummaryError(400, "Invalid drop-off point for the selected destination.");

    const vehicleRow = must(vehicle);
    const operatorRow = must(operator);
    if (!vehicleRow || !operatorRow) throw new SummaryError(404, "Trip not found.");

    const [operatorName, layout, fares, booked, routeStops] = await Promise.all([
      this.db.rpc("user_display_name", { p_user_id: operatorRow.owner_id }),
      this.db
        .from("vehicle_layouts")
        .select("name,seat_map")
        .eq("id", vehicleRow.vehicle_layout_id)
        .maybeSingle(),
      this.db
        .from("trip_seat_fares")
        .select("seat_code,price")
        .eq("trip_id", trip.id)
        .eq("from_stop_order", from.stop_order)
        .eq("to_stop_order", to.stop_order)
        .in("seat_code", codes),
      this.db
        .from("booking_seats")
        .select("seat_code")
        .eq("trip_id", trip.id)
        .eq("service_date", input.travel_date)
        .eq("active", true)
        .gte("segment_no", from.stop_order)
        .lt("segment_no", to.stop_order)
        .in("seat_code", codes),
      this.db
        .from("trip_stops")
        .select("stop_order")
        .eq("trip_id", trip.id)
        .gte("stop_order", from.stop_order)
        .lte("stop_order", to.stop_order),
    ]);

    if ((must(routeStops) ?? []).length !== to.stop_order - from.stop_order + 1)
      throw new SummaryError(409, "Trip route is missing one or more stops.");

    const layoutRow = must(layout);
    if (!layoutRow) throw new SummaryError(404, "Vehicle layout not found.");
    const bookable = new Set(passengerSeatCodes(layoutRow.seat_map));
    if (codes.some((code) => !bookable.has(code)))
      throw new SummaryError(409, "One or more selected seats are not bookable.");

    if ((must(booked) ?? []).length > 0)
      throw new SummaryError(409, "One or more selected seats are already booked.");

    const fareRows = (must(fares) ?? []) as { seat_code: string; price: number | string }[];
    const fareBySeat = new Map(fareRows.map((row) => [row.seat_code, Number(row.price)]));
    if (codes.some((code) => !fareBySeat.has(code)))
      throw new SummaryError(409, "Fare is not configured for every selected seat and route.");

    const departsAt = stopMoment(from, "depart", input.travel_date, trip.time_zone);
    let arrivesAt = stopMoment(to, "arrive", input.travel_date, trip.time_zone);
    if (departsAt && new Date(departsAt).getTime() <= Date.now())
      throw new SummaryError(409, "This trip has already departed.");
    // Times-only schedules can cross midnight; the drop-off is then the next day.
    if (departsAt && arrivesAt && new Date(arrivesAt) < new Date(departsAt))
      arrivesAt = new Date(new Date(arrivesAt).getTime() + DAY_MS).toISOString();

    const items = codes.map((code) => ({
      seat_code: code,
      amount: fareBySeat.get(code) as number,
    }));
    const total = Math.round(items.reduce((sum, item) => sum + item.amount, 0) * 100) / 100;

    return {
      trip_id: trip.id,
      travel_date: input.travel_date,
      origin: from.location?.name ?? "",
      destination: to.location?.name ?? "",
      departs_at: departsAt,
      arrives_at: arrivesAt,
      duration_minutes:
        departsAt && arrivesAt
          ? Math.max(
              0,
              Math.round((new Date(arrivesAt).getTime() - new Date(departsAt).getTime()) / MINUTE_MS),
            )
          : null,
      pickup_point: { id: pickup.id, name: pickup.name },
      dropoff_point: { id: dropoff.id, name: dropoff.name },
      operator: { name: typeof must(operatorName) === "string" ? (must(operatorName) as string) : null },
      vehicle: { name: layoutRow.name, plate_no: vehicleRow.plate_no },
      seats: { count: codes.length, codes },
      fare_breakdown: { currency: "INR", items, total },
      hold_minutes: await readBookingHoldMinutes(this.db),
      customer: {
        name: input.customer_name,
        phone: input.customer_phone,
        email: input.customer_email,
      },
    };
  }
}
