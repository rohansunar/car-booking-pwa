import type {
  CreateTripInput,
  OperatorTripStore,
  TripFields,
} from "./types.ts";

const TRIP_COLUMNS =
  "id,operator_id,vehicle_id,driver_user_id,operating_days,time_zone,status,created_at,updated_at";

export class OperatorTripService implements OperatorTripStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token);
    return error || !data.user ? null : data.user.id;
  }

  async getVehicleOperatorId(vehicleId: string): Promise<string | null> {
    const { data, error } = await this.db
      .from("vehicles")
      .select("operator_id")
      .eq("id", vehicleId)
      .maybeSingle();
    if (error) throw error;
    return data?.operator_id ?? null;
  }

  async getTripOperatorId(tripId: string): Promise<string | null> {
    const { data, error } = await this.db
      .from("trips")
      .select("operator_id")
      .eq("id", tripId)
      .maybeSingle();
    if (error) throw error;
    return data?.operator_id ?? null;
  }

  async getTripScheduleType(
    tripId: string,
  ): Promise<"once" | "recurring" | null> {
    const { data, error } = await this.db
      .from("trips")
      .select("operating_days")
      .eq("id", tripId)
      .maybeSingle();
    if (error) throw error;
    if (!data) return null;
    return data.operating_days === null ? "once" : "recurring";
  }

  async authorize(userId: string, operatorId: string): Promise<boolean> {
    // Require both active membership and the operator-scoped trip permission.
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

  async list(vehicleId: string): Promise<unknown[]> {
    const { data, error } = await this.db
      .from("trips")
      .select(TRIP_COLUMNS)
      .eq("vehicle_id", vehicleId)
      .order("updated_at", { ascending: false })
      .order("created_at", { ascending: false })
      .order("id");
    if (error) throw error;
    return data ?? [];
  }

  async create(input: CreateTripInput): Promise<unknown> {
    const { data, error } = await this.db
      .from("trips")
      .insert(input)
      .select(TRIP_COLUMNS)
      .single();
    if (error) throw error;
    return data;
  }

  async update(
    tripId: string,
    input: Partial<TripFields>,
  ): Promise<unknown | null> {
    const { data, error } = await this.db
      .from("trips")
      .update(input)
      .eq("id", tripId)
      .select(TRIP_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async remove(tripId: string): Promise<boolean> {
    const { data, error } = await this.db
      .from("trips")
      .delete()
      .eq("id", tripId)
      .select("id")
      .maybeSingle();
    if (error) throw error;
    return Boolean(data);
  }
}
