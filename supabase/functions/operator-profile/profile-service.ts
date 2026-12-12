import type { OperatorProfileInput, OperatorProfileStore } from "./types.ts";

const OPERATOR_COLUMNS = "id,upi_id,status,created_at";

export class OperatorProfileService implements OperatorProfileStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token);
    return error || !data.user ? null : data.user.id;
  }

  async getOperatorId(userId: string): Promise<string | null> {
    const { data, error } = await this.db
      .from("operator_members")
      .select("operator_id,created_at")
      .eq("user_id", userId)
      .eq("status", "active")
      .order("created_at")
      .limit(1)
      .maybeSingle();
    if (error) throw error;
    return data?.operator_id ?? null;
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
      .eq("permission_key", "operator.manage")
      .maybeSingle();
    return !error && Boolean(data);
  }

  async getProfile(
    userId: string,
    operatorId: string,
  ): Promise<unknown | null> {
    const [profileResult, operatorResult] = await Promise.all([
      this.db
        .from("profiles")
        .select("full_name,phone")
        .eq("id", userId)
        .maybeSingle(),
      this.db
        .from("operators")
        .select(OPERATOR_COLUMNS)
        .eq("id", operatorId)
        .maybeSingle(),
    ]);
    if (profileResult.error) throw profileResult.error;
    if (operatorResult.error) throw operatorResult.error;
    if (!operatorResult.data) return null;
    return {
      id: operatorResult.data.id,
      display_name: profileResult.data?.full_name ?? null,
      phone: profileResult.data?.phone ?? null,
      upi_id: operatorResult.data.upi_id,
      status: operatorResult.data.status,
      created_at: operatorResult.data.created_at,
    };
  }

  async saveProfile(
    userId: string,
    operatorId: string,
    input: OperatorProfileInput,
  ): Promise<unknown | null> {
    const { error: profileError } = await this.db.from("profiles").upsert(
      {
        id: userId,
        full_name: input.display_name,
        phone: input.phone,
      },
      { onConflict: "id" },
    );
    if (profileError) throw profileError;
    const { data, error } = await this.db
      .from("operators")
      .update({ upi_id: input.upi_id })
      .eq("id", operatorId)
      .select(OPERATOR_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    if (!data) return null;
    return {
      id: data.id,
      display_name: input.display_name,
      phone: input.phone,
      upi_id: data.upi_id,
      status: data.status,
      created_at: data.created_at,
    };
  }
}
