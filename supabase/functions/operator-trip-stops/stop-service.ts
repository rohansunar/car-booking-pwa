import type {
  OperatorTripStopStore,
  TripStopFields,
  TripStopTrip,
} from "./types.ts";

const STOP_COLUMNS =
  "id,trip_id,location_id,stop_order,arrives_at,departs_at,arrives_time,departs_time";

export class OperatorTripStopService implements OperatorTripStopStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token);
    return error || !data.user ? null : data.user.id;
  }

  async getTrip(
    tripId: string,
    vehicleId: string,
  ): Promise<TripStopTrip | null> {
    const { data, error } = await this.db
      .from("trips")
      .select("operator_id,operating_days")
      .eq("id", tripId)
      .eq("vehicle_id", vehicleId)
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async locationAlreadyOnTrip(
    tripId: string,
    locationId: string,
  ): Promise<boolean> {
    const { data, error } = await this.db
      .from("trip_stops")
      .select("id")
      .eq("trip_id", tripId)
      .eq("location_id", locationId)
      .limit(1);
    if (error) throw error;
    return Boolean(data?.length);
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

  async list(tripId: string): Promise<unknown[]> {
    const { data, error } = await this.db
      .from("trip_stops")
      .select(STOP_COLUMNS)
      .eq("trip_id", tripId)
      .order("stop_order");
    if (error) throw error;
    // Each stop carries its location's catalog points and which are selected.
    return Promise.all(
      (data ?? []).map(async (stop: { id: string }) => {
        const { data: options, error: optionsError } = await this.db.rpc(
          "trip_stop_point_options",
          { p_trip_stop: stop.id },
        );
        if (optionsError) throw optionsError;
        return {
          ...stop,
          points: (options ?? []).map(
            (point: { id: string; name: string; selected: boolean }) => ({
              id: point.id,
              name: point.name,
              selected: point.selected,
            }),
          ),
        };
      }),
    );
  }

  async setPoints(tripId: string, stopId: string, pointIds: string[]): Promise<boolean> {
    const { data: stop, error: stopError } = await this.db
      .from("trip_stops")
      .select("id")
      .eq("id", stopId)
      .eq("trip_id", tripId)
      .maybeSingle();
    if (stopError) throw stopError;
    if (!stop) return false;
    const { error } = await this.db.rpc("set_trip_stop_points", {
      p_trip_stop: stopId,
      p_points: pointIds,
    });
    if (error) throw error;
    return true;
  }

  async create(tripId: string, fields: TripStopFields): Promise<unknown> {
    const { data: lastStop, error: lastStopError } = await this.db
      .from("trip_stops")
      .select("stop_order")
      .eq("trip_id", tripId)
      .order("stop_order", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (lastStopError) throw lastStopError;
    const stopOrder = (lastStop?.stop_order ?? 0) + 1;
    const { data: stop, error: stopError } = await this.db
      .from("trip_stops")
      .insert({ ...fields, trip_id: tripId, stop_order: stopOrder })
      .select(STOP_COLUMNS)
      .single();
    if (stopError) throw stopError;
    return stop;
  }

  async update(
    tripId: string,
    stopId: string,
    fields: TripStopFields,
  ): Promise<unknown | null> {
    const { data, error } = await this.db
      .from("trip_stops")
      .update(fields)
      .eq("id", stopId)
      .eq("trip_id", tripId)
      .select(STOP_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async remove(
    tripId: string,
    stopId: string,
  ): Promise<"deleted" | "not_found" | "not_last"> {
    const { data: stop, error: stopError } = await this.db
      .from("trip_stops")
      .select("id,stop_order")
      .eq("id", stopId)
      .eq("trip_id", tripId)
      .maybeSingle();
    if (stopError) throw stopError;
    if (!stop) return "not_found";
    const { data: lastStop, error: lastStopError } = await this.db
      .from("trip_stops")
      .select("stop_order")
      .eq("trip_id", tripId)
      .order("stop_order", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (lastStopError) throw lastStopError;
    if (stop.stop_order !== lastStop?.stop_order) return "not_last";

    const { data, error } = await this.db
      .from("trip_stops")
      .delete()
      .eq("id", stopId)
      .eq("trip_id", tripId)
      .select("id")
      .maybeSingle();
    if (error) throw error;
    return data ? "deleted" : "not_found";
  }
}
