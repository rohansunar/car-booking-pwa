import type { OperatorVehicleStore, VehicleInput } from "./types.ts";

const VEHICLE_COLUMNS =
  "id,operator_id,plate_no,status,seat_count,vehicle_layout_id";

export class OperatorVehicleService implements OperatorVehicleStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    // Validate the caller token separately because vehicle queries use the admin client.
    const { data, error } = await this.db.auth.getUser(token);
    if (error || !data.user) return null;
    return data.user.id;
  }

  async authorize(userId: string, operatorId: string): Promise<boolean> {
    const { data: membership, error: membershipError } = await this.db
      .from("operator_members")
      .select("role_id")
      .eq("user_id", userId)
      .eq("operator_id", operatorId)
      .eq("status", "active")
      .maybeSingle();
    if (membershipError || !membership) return false;
    const { data: permission, error: permissionError } = await this.db
      .from("role_permissions")
      .select("permission_key")
      .eq("role_id", membership.role_id)
      .eq("permission_key", "vehicles.manage")
      .maybeSingle();
    return !permissionError && Boolean(permission);
  }

  async list(operatorId: string): Promise<unknown[]> {
    const { data, error } = await this.db
      .from("vehicles")
      .select(VEHICLE_COLUMNS)
      .eq("operator_id", operatorId)
      .order("plate_no");
    if (error) throw error;
    return data ?? [];
  }

  async getOperatorId(userId: string): Promise<string | null> {
    // Use the user's earliest active membership as their default operator.
    const { data, error } = await this.db
      .from("operator_members")
      .select("operator_id")
      .eq("user_id", userId)
      .eq("status", "active")
      .order("created_at")
      .limit(1)
      .maybeSingle();
    if (error) throw error;
    return data?.operator_id ?? null;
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

  async create(input: VehicleInput): Promise<unknown> {
    const { data: layout, error: layoutError } = await this.db
      .from("vehicle_layouts")
      .select("seat_count")
      .eq("id", input.vehicle_layout_id)
      .maybeSingle();
    if (layoutError) throw layoutError;
    if (!layout) throw { code: "23503" };
    const { data, error } = await this.db
      .from("vehicles")
      .insert({ ...input, seat_count: layout.seat_count })
      .select(VEHICLE_COLUMNS)
      .single();
    if (error) throw error;
    return data;
  }

  async update(
    vehicleId: string,
    input: Pick<VehicleInput, "plate_no" | "vehicle_layout_id" | "status">,
  ): Promise<unknown | null> {
    const { data: layout, error: layoutError } = await this.db
      .from("vehicle_layouts")
      .select("seat_count")
      .eq("id", input.vehicle_layout_id)
      .maybeSingle();
    if (layoutError) throw layoutError;
    if (!layout) throw { code: "23503" };
    const { data, error } = await this.db
      .from("vehicles")
      .update({ ...input, seat_count: layout.seat_count })
      .eq("id", vehicleId)
      .select(VEHICLE_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data;
  }

  async remove(vehicleId: string): Promise<boolean> {
    const { data, error } = await this.db
      .from("vehicles")
      .delete()
      .eq("id", vehicleId)
      .select("id")
      .maybeSingle();
    if (error) throw error;
    return Boolean(data);
  }
}
