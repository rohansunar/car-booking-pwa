import type {
  AdminVehicleFields,
  AdminVehicleStore,
  AdminVehicleTrip,
} from "./types.ts";

const VEHICLE_COLUMNS =
  "id,operator_id,plate_no,status,seat_count,vehicle_layout_id";

export class AdminVehicleService implements AdminVehicleStore {
  constructor(private readonly db: any) {}

  private async account(userId: string | null) {
    if (!userId) return null;
    const [name, phone] = await Promise.all([
      this.db.rpc("user_display_name", { p_user_id: userId }),
      this.db.rpc("user_phone", { p_user_id: userId }),
    ]);
    if (name.error) throw name.error;
    if (phone.error) throw phone.error;
    return {
      full_name: typeof name.data === "string" ? name.data : null,
      phone: typeof phone.data === "string" ? phone.data : null,
    };
  }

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
        "id,operator_id,plate_no,status,seat_count,vehicle_layout_id,operator:operators!vehicles_operator_id_fkey(owner_id)",
      )
      .order("plate_no");
    if (error) throw error;
    const owners = new Map<string, string | null>();
    const rows = await Promise.all(
      (data ?? []).map(async (vehicle: any) => {
        const ownerId: string | null = vehicle.operator?.owner_id ?? null;
        if (ownerId && !owners.has(ownerId)) {
          owners.set(ownerId, (await this.account(ownerId))?.full_name ?? null);
        }
        return {
          id: vehicle.id,
          operator_id: vehicle.operator_id,
          operator_name: ownerId ? owners.get(ownerId) ?? null : null,
          plate_no: vehicle.plate_no,
          status: vehicle.status,
          seat_count: vehicle.seat_count,
          vehicle_layout_id: vehicle.vehicle_layout_id,
        };
      }),
    );
    return rows;
  }

  async listTrips(vehicleId: string): Promise<AdminVehicleTrip[]> {
    const { data: trips, error: tripsError } = await this.db
      .from("trips")
      .select(
        "id,status,operating_days,time_zone,created_at,updated_at,driver_user_id",
      )
      .eq("vehicle_id", vehicleId)
      .order("created_at", { ascending: false });
    if (tripsError) throw tripsError;
    if (!trips?.length) return [];

    const driverIds = [
      ...new Set(
        trips
          .map((trip: any) => trip.driver_user_id)
          .filter((id: string | null): id is string => Boolean(id)),
      ),
    ];
    const drivers = new Map<string, { full_name: string | null; phone: string | null }>();
    await Promise.all(
      driverIds.map(async (driverId) => {
        const details = await this.account(driverId);
        if (details) drivers.set(driverId, details);
      }),
    );

    const tripIds = trips.map((trip: { id: string }) => trip.id);
    const [stopsResult, faresResult] = await Promise.all([
      this.db
        .from("trip_stops")
        .select(
          "trip_id,stop_order,arrives_at,departs_at,arrives_time,departs_time,location:locations!trip_stops_location_id_fkey(name)",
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
      ({ driver_user_id, ...trip }: any) => ({
        ...trip,
        driver: driver_user_id ? drivers.get(driver_user_id) ?? null : null,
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
