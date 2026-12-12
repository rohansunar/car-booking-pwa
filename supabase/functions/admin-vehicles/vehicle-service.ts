import type { AdminVehicleFields, AdminVehicleStore } from "./types.ts";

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
      .select(VEHICLE_COLUMNS)
      .order("plate_no");
    if (error) throw error;
    return data ?? [];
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
