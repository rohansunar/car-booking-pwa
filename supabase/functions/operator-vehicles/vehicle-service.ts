import type { OperatorVehicleStore, VehicleInput } from "./types.ts";

export class OperatorVehicleService implements OperatorVehicleStore {
  constructor(private readonly db: any) {}

  async authorize(token: string, operatorId: string): Promise<boolean> {
    // Resolve the bearer token explicitly because this function uses the service role client.
    const { data: auth, error: authError } = await this.db.auth.getUser(token);
    console.log("User", auth, "authError", authError)
    if (authError || !auth.user) return false;
    const { data: membership, error: membershipError } = await this.db.from("operator_members")
      .select("role_id")
      .eq("operator_id", operatorId)
      .eq("user_id", auth.user.id)
      .eq("status", "active")
      .maybeSingle();
    if (membershipError || !membership) return false;
    const { data: permission, error: permissionError } = await this.db.from("role_permissions")
      .select("permission_key").eq("role_id", membership.role_id)
      .eq("permission_key", "vehicles.manage").maybeSingle();
    return !permissionError && Boolean(permission);
  }

  async list(operatorId: string): Promise<unknown[]> {
    const { data, error } = await this.db.from("vehicles")
      .select("id,operator_id,plate_no,seat_count")
      .eq("operator_id", operatorId).order("plate_no");
    if (error) throw error;
    return data ?? [];
  }

  async getOperatorId(vehicleId: string): Promise<string | null> {
    const { data, error } = await this.db.from("vehicles").select("operator_id").eq("id", vehicleId).maybeSingle();
    if (error) throw error;
    return data?.operator_id ?? null;
  }

  async create(input: VehicleInput): Promise<unknown> {
    const { data, error } = await this.db.from("vehicles")
      .insert(input).select("id,operator_id,plate_no,seat_count").single();
    if (error) throw error;
    return data;
  }

  async update(vehicleId: string, input: Pick<VehicleInput, "plate_no" | "seat_count">): Promise<unknown | null> {
    const { data, error } = await this.db.from("vehicles").update(input)
      .eq("id", vehicleId).select("id,operator_id,plate_no,seat_count").maybeSingle();
    if (error) throw error;
    return data;
  }

  async remove(vehicleId: string): Promise<boolean> {
    const { data, error } = await this.db.from("vehicles").delete().eq("id", vehicleId)
      .select("id").maybeSingle();
    if (error) throw error;
    return Boolean(data);
  }
}
