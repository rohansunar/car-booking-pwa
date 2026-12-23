import { legacySeatRows, passengerSeatCodes } from "../_shared/seat-layout.ts";
import type {
  OperatorTripFareStore,
  TripFareContext,
  TripFareFields,
} from "./types.ts";

const FARE_COLUMNS = "trip_id,from_stop_order,to_stop_order,seat_code,price";

export class OperatorTripFareService implements OperatorTripFareStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token);
    return error || !data.user ? null : data.user.id;
  }

  async getTripContext(
    tripId: string,
    vehicleId: string,
  ): Promise<TripFareContext | null> {
    const { data: trip, error: tripError } = await this.db
      .from("trips")
      .select("operator_id,vehicle_id")
      .eq("id", tripId)
      .eq("vehicle_id", vehicleId)
      .maybeSingle();
    if (tripError) throw tripError;
    if (!trip) return null;

    const { data: vehicle, error: vehicleError } = await this.db
      .from("vehicles")
      .select("operator_id,vehicle_layout_id")
      .eq("id", vehicleId)
      .maybeSingle();
    if (vehicleError) throw vehicleError;
    if (!vehicle || vehicle.operator_id !== trip.operator_id) return null;
    const [
      { data: layout, error: layoutError },
      { data: stops, error: stopsError },
    ] = await Promise.all([
      this.db
        .from("vehicle_layouts")
        .select("id,seat_count,seat_map")
        .eq("id", vehicle.vehicle_layout_id)
        .maybeSingle(),
      this.db
        .from("trip_stops")
        .select("stop_order")
        .eq("trip_id", tripId)
        .order("stop_order"),
    ]);
    if (layoutError) throw layoutError;
    if (stopsError) throw stopsError;
    return {
      operator_id: trip.operator_id,
      seat_codes: passengerSeatCodes(layout?.seat_map),
      seat_rows: legacySeatRows(layout?.seat_map),
      layout: layout ?? null,
      stop_orders: (stops ?? []).map(
        (stop: { stop_order: number }) => stop.stop_order,
      ),
    };
  }

  async authorize(userId: string, operatorId: string): Promise<boolean> {
    const { data: member, error: memberError } = await this.db
      .from("operator_members")
      .select("role_id")
      .eq("user_id", userId)
      .eq("operator_id", operatorId)
      .eq("status", "active")
      .maybeSingle();
    if (memberError || !member) return false;
    const { data, error } = await this.db
      .from("role_permissions")
      .select("permission_key")
      .eq("role_id", member.role_id)
      .eq("permission_key", "trips.manage")
      .maybeSingle();
    return !error && Boolean(data);
  }

  async list(tripId: string): Promise<TripFareFields[]> {
    // The API caps rows per request, and a truncated read would report set fares as unset.
    const fares: TripFareFields[] = [];
    while (true) {
      const { data, error } = await this.db
        .from("trip_seat_fares")
        .select(FARE_COLUMNS)
        .eq("trip_id", tripId)
        .order("from_stop_order")
        .order("to_stop_order")
        .order("seat_code")
        .range(fares.length, fares.length + 999);
      if (error) throw error;
      if (!data?.length) return fares;
      fares.push(...data);
    }
  }

  async create(tripId: string, fields: TripFareFields): Promise<unknown> {
    const { data, error } = await this.db
      .from("trip_seat_fares")
      .insert({ ...fields, trip_id: tripId })
      .select(FARE_COLUMNS)
      .single();
    if (error) throw error;
    return data;
  }

  async update(
    tripId: string,
    key: Omit<TripFareFields, "price">,
    price: number,
  ): Promise<unknown | null> {
    const { data, error } = await this.db
      .from("trip_seat_fares")
      .update({ price })
      .eq("trip_id", tripId)
      .eq("from_stop_order", key.from_stop_order)
      .eq("to_stop_order", key.to_stop_order)
      .eq("seat_code", key.seat_code)
      .select(FARE_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async remove(
    tripId: string,
    key: Omit<TripFareFields, "price">,
  ): Promise<boolean> {
    const { data, error } = await this.db
      .from("trip_seat_fares")
      .delete()
      .eq("trip_id", tripId)
      .eq("from_stop_order", key.from_stop_order)
      .eq("to_stop_order", key.to_stop_order)
      .eq("seat_code", key.seat_code)
      .select("trip_id")
      .maybeSingle();
    if (error) throw error;
    return Boolean(data);
  }
}
