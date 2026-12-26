import { localDateTimeToIso } from "../_shared/recurrence.ts";
import type { FindBookingReader, FindBookingResult } from "./types.ts";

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
  return [...codes].sort((a, b) =>
    a.localeCompare(b, undefined, { numeric: true }),
  );
}

export class FindBookingService implements FindBookingReader {
  constructor(private readonly db: any) {}

  async find(reference: string): Promise<FindBookingResult | null> {
    const booking = must(
      await this.db
        .from("bookings")
        .select(
          "id,booking_number,trip_id,operator_id,start_stop_id,end_stop_id,pickup_point_id,dropoff_point_id,service_date,status,payment_status,total_amount,upi_transaction_id",
        )
        .eq("booking_number", reference)
        .maybeSingle(),
    ) as {
      id: string;
      booking_number: string;
      trip_id: string;
      operator_id: string;
      start_stop_id: string;
      end_stop_id: string;
      pickup_point_id: string | null;
      dropoff_point_id: string | null;
      service_date: string;
      status: string;
      payment_status: string;
      total_amount: number | string;
      upi_transaction_id: string | null;
    } | null;
    if (!booking) return null;

    const trip = must(
      await this.db
        .from("trips")
        .select("id,operator_id,vehicle_id,time_zone")
        .eq("id", booking.trip_id)
        .maybeSingle(),
    ) as {
      id: string;
      operator_id: string;
      vehicle_id: string;
      time_zone: string;
    } | null;
    if (!trip) throw new Error("Booking trip is missing.");

    const pointIds = [
      booking.pickup_point_id,
      booking.dropoff_point_id,
    ].filter((id): id is string => id !== null);

    const [stopsResult, pointsResult, seatsResult, operatorResult, vehicleResult] =
      await Promise.all([
        this.db
          .from("trip_stops")
          .select(
            "id,stop_order,location_id,arrives_at,departs_at,arrives_time,departs_time,location:locations(name)",
          )
          .in("id", [booking.start_stop_id, booking.end_stop_id]),
        pointIds.length
          ? this.db
              .from("location_points")
              .select("id,name")
              .in("id", pointIds)
          : Promise.resolve({ data: [], error: null }),
        this.db
          .from("booking_seats")
          .select("seat_code")
          .eq("booking_id", booking.id)
          .eq("active", true),
        this.db
          .from("operators")
          .select("owner_id")
          .eq("id", booking.operator_id)
          .maybeSingle(),
        this.db
          .from("vehicles")
          .select("plate_no,vehicle_layout_id")
          .eq("id", trip.vehicle_id)
          .maybeSingle(),
      ]);

    const stops = (must(stopsResult) ?? []) as StopRow[];
    const from = stops.find((stop) => stop.id === booking.start_stop_id);
    const to = stops.find((stop) => stop.id === booking.end_stop_id);
    if (!from || !to) throw new Error("Booking stops are missing.");

    const points = (must(pointsResult) ?? []) as Array<{
      id: string;
      name: string;
    }>;
    const pickup = points.find(
      (point) => point.id === booking.pickup_point_id,
    );
    const dropoff = points.find(
      (point) => point.id === booking.dropoff_point_id,
    );

    const seatCodes = sortSeatCodes([
      ...new Set(
        ((must(seatsResult) ?? []) as Array<{ seat_code: string }>).map(
          (seat) => seat.seat_code,
        ),
      ),
    ]);

    const operator = must(operatorResult) as { owner_id: string } | null;
    const vehicle = must(vehicleResult) as {
      plate_no: string;
      vehicle_layout_id: string;
    } | null;

    const [displayNameResult, phoneResult, ownerResult, layoutResult] = await Promise.all([
      operator?.owner_id
        ? this.db.rpc("user_display_name", { p_user_id: operator.owner_id })
        : Promise.resolve({ data: null, error: null }),
      operator?.owner_id
        ? this.db.rpc("user_phone", { p_user_id: operator.owner_id })
        : Promise.resolve({ data: null, error: null }),
      operator?.owner_id
        ? this.db.auth.admin.getUserById(operator.owner_id)
        : Promise.resolve({ data: { user: null }, error: null }),
      vehicle?.vehicle_layout_id
        ? this.db
            .from("vehicle_layouts")
            .select("name")
            .eq("id", vehicle.vehicle_layout_id)
            .maybeSingle()
        : Promise.resolve({ data: null, error: null }),
    ]);
    const displayName = must(displayNameResult);
    const phone = must(phoneResult);
    if (ownerResult.error) throw ownerResult.error;
    const operatorEmail = ownerResult.data?.user?.email ?? null;
    const layout = must(layoutResult) as { name: string } | null;

    const departsAt = stopMoment(
      from,
      "depart",
      booking.service_date,
      trip.time_zone,
    );
    let arrivesAt = stopMoment(
      to,
      "arrive",
      booking.service_date,
      trip.time_zone,
    );
    if (departsAt && arrivesAt && new Date(arrivesAt) < new Date(departsAt)) {
      arrivesAt = new Date(
        new Date(arrivesAt).getTime() + DAY_MS,
      ).toISOString();
    }

    return {
      id: booking.id,
      booking_number: booking.booking_number,
      status: booking.status,
      payment_status: booking.payment_status,
      total_amount: Number(booking.total_amount),
      service_date: booking.service_date,
      trip: {
        trip_id: trip.id,
        origin: from.location?.name ?? "",
        destination: to.location?.name ?? "",
        departs_at: departsAt,
        arrives_at: arrivesAt,
        duration_minutes:
          departsAt && arrivesAt
            ? Math.max(
                0,
                Math.round(
                  (new Date(arrivesAt).getTime() -
                    new Date(departsAt).getTime()) /
                    MINUTE_MS,
                ),
              )
            : null,
        operator: {
          name: typeof displayName === "string" ? displayName : null,
          phone: typeof phone === "string" && phone.trim() ? phone.trim() : null,
          email: operatorEmail,
        },
        vehicle: {
          name: layout?.name ?? vehicle?.plate_no ?? "",
          plate_no: vehicle?.plate_no ?? "",
        },
      },
      seats: { count: seatCodes.length, codes: seatCodes },
      pickup_point: pickup ? { id: pickup.id, name: pickup.name } : null,
      dropoff_point: dropoff ? { id: dropoff.id, name: dropoff.name } : null,
      payment: { transaction_id: booking.upi_transaction_id },
    };
  }
}
