import type { Operator, OperatorFields, OperatorStore } from "./types.ts";

const OPERATOR_COLUMNS = "id,owner_id,upi_id,status,created_at";

export class OperatorService implements OperatorStore {
  constructor(private readonly db: any) {}

  private async ownerDetails(ownerId: string) {
    const [name, phone] = await Promise.all([
      this.db.rpc("user_display_name", { p_user_id: ownerId }),
      this.db.rpc("user_phone", { p_user_id: ownerId }),
    ]);
    if (name.error) throw name.error;
    if (phone.error) throw phone.error;
    return {
      display_name: typeof name.data === "string" ? name.data : null,
      phone: typeof phone.data === "string" ? phone.data : null,
    };
  }

  private async present(operator: any): Promise<Operator> {
    const details = await this.ownerDetails(operator.owner_id);
    return {
      id: operator.id,
      owner_id: operator.owner_id,
      display_name: details.display_name,
      phone: details.phone,
      upi_id: operator.upi_id,
      status: operator.status,
      created_at: operator.created_at,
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

  async list(): Promise<Operator[]> {
    const { data, error } = await this.db
      .from("operators")
      .select(OPERATOR_COLUMNS)
      .order("created_at", { ascending: false });
    if (error) throw error;
    return Promise.all((data ?? []).map((operator: any) => this.present(operator)));
  }

  async create(
    ownerId: string,
    fields: OperatorFields,
  ): Promise<Operator | null> {
    const { data, error } = await this.db
      .from("operators")
      .insert({
        owner_id: ownerId,
        upi_id: fields.upi_id ?? null,
        status: fields.status ?? "pending",
      })
      .select(OPERATOR_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data ? this.present(data) : null;
  }

  async update(
    operatorId: string,
    fields: OperatorFields,
  ): Promise<Operator | null> {
    const { data, error } = await this.db
      .from("operators")
      .update({
        ...(fields.upi_id !== undefined ? { upi_id: fields.upi_id } : {}),
        ...(fields.status !== undefined ? { status: fields.status } : {}),
      })
      .eq("id", operatorId)
      .select(OPERATOR_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data ? this.present(data) : null;
  }

  async delete(operatorId: string): Promise<boolean> {
    const { data, error } = await this.db
      .from("operators")
      .delete()
      .eq("id", operatorId)
      .select("id")
      .maybeSingle();
    if (error) throw error;
    return Boolean(data);
  }
}
