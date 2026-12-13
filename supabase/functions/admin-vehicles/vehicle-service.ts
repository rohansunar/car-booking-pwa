import type {
  AdminVehicleFields,
  AdminVehicleStore,
  AdminVehicleTrip,
} from "./types.ts";

const VEHICLE_COLUMNS =
  "id,operator_id,plate_no,status,seat_count,vehicle_layout_id";

export class AdminVehicleService implements AdminVehicleStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token);
    return error || !data.user ? null : data.user.id;
  }

  async isPlatformAdmin(userId: string): Promise<boolean> {
    const { data: member, error: memberError } = await this.db
      .from("platform_members")
      .select("role_id")
      .eq("user_id", userId)
      .eq("status", "active")
      .maybeSingle();
    if (memberError || !member) return false;
    const { data: role, error: roleError } = await this.db
      .from("roles")
      .select("id")
      .eq("id", member.role_id)
      .eq("scope", "platform")
      .eq("name", "Super Admin")
      .maybeSingle();
    return !roleError && Boolean(role);
  }

  async list(): Promise<unknown[]> {
    const { data, error } = await this.db
      .from("vehicles")
      .select(
        "id,operator_id,plate_no,status,seat_count,vehicle_layout_id,operator:operators!vehicles_operator_id_fkey(owner:profiles!operators_owner_id_fkey(full_name))",
      )
      .order("plate_no");
    if (error) throw error;
    return (data ?? []).map((vehicle: any) => ({
      id: vehicle.id,
      operator_id: vehicle.operator_id,
      operator_name: vehicle.operator?.owner?.full_name ?? null,
      plate_no: vehicle.plate_no,
      status: vehicle.status,
      seat_count: vehicle.seat_count,
      vehicle_layout_id: vehicle.vehicle_layout_id,
    }));
  }

  async listTrips(vehicleId: string): Promise<AdminVehicleTrip[]> {
    const { data: trips, error: tripsError } = await this.db
      .from("trips")
      .select(
        "id,status,departs_at,arrives_at,operating_days,time_zone,driver:profiles!trips_driver_user_id_fkey(full_name,phone)",
      )
      .eq("vehicle_id", vehicleId)
      .order("departs_at", { ascending: true, nullsFirst: false });
    if (tripsError) throw tripsError;
    if (!trips?.length) return [];

    const tripIds = trips.map((trip: { id: string }) => trip.id);
    const [stopsResult, faresResult] = await Promise.all([
      this.db
        .from("trip_stops")
        .select(
          "trip_id,stop_order,arrives_at,departs_at,arrives_time,departs_time,location:locations!trip_stops_location_id_fkey(name,city)",
        )
        .in("trip_id", tripIds)
        .order("trip_id")
        .order("stop_order"),
      this.db
        .from("trip_seat_fares")
        .select("trip_id,from_stop_order,to_stop_order,seat_code,price")
        .in("trip_id", tripIds)
        .order("trip_id")
        .order("from_stop_order")
        .order("to_stop_order")
        .order("seat_code"),
    ]);
    if (stopsResult.error) throw stopsResult.error;
    if (faresResult.error) throw faresResult.error;

    const stopsByTrip = new Map<string, AdminVehicleTrip["stops"]>();
    for (const stop of stopsResult.data ?? []) {
      const stops = stopsByTrip.get(stop.trip_id) ?? [];
      stops.push({
        stop_order: stop.stop_order,
        arrives_at: stop.arrives_at,
        departs_at: stop.departs_at,
        arrives_time: stop.arrives_time,
        departs_time: stop.departs_time,
        location: stop.location,
      });
      stopsByTrip.set(stop.trip_id, stops);
    }

    const faresByTrip = new Map<string, AdminVehicleTrip["seat_fares"]>();
    for (const fare of faresResult.data ?? []) {
      const fares = faresByTrip.get(fare.trip_id) ?? [];
      fares.push({
        from_stop_order: fare.from_stop_order,
        to_stop_order: fare.to_stop_order,
        seat_code: fare.seat_code,
        price: fare.price,
      });
      faresByTrip.set(fare.trip_id, fares);
    }

    return trips.map(
      (trip: Omit<AdminVehicleTrip, "stops" | "seat_fares">) => ({
        ...trip,
        stops: stopsByTrip.get(trip.id) ?? [],
        seat_fares: faresByTrip.get(trip.id) ?? [],
      }),
    );
  }

  async update(
    vehicleId: string,
    fields: AdminVehicleFields,
  ): Promise<unknown | null> {
    let seatCount: number | undefined;
    if (fields.vehicle_layout_id) {
      const { data: layout, error: layoutError } = await this.db
        .from("vehicle_layouts")
        .select("seat_count")
        .eq("id", fields.vehicle_layout_id)
        .maybeSingle();
      if (layoutError) throw layoutError;
      if (!layout) throw { code: "INVALID_VEHICLE_LAYOUT" };
      seatCount = layout.seat_count;
    }

    const { data, error } = await this.db
      .from("vehicles")
      .update({
        ...fields,
        ...(seatCount === undefined ? {} : { seat_count: seatCount }),
      })
      .eq("id", vehicleId)
      .select(VEHICLE_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data;
  }
}
