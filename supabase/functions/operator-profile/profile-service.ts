import type {
  OperatorAccount,
  OperatorProfileInput,
  OperatorProfileStore,
} from "./types.ts";

const OPERATOR_COLUMNS = "id,upi_id,status,created_at";

function textValue(value: unknown): string | null {
  return typeof value === "string" && value.trim() ? value.trim() : null;
}

export class OperatorProfileService implements OperatorProfileStore {
  constructor(private readonly db: any) {}

  async getAccount(token: string): Promise<OperatorAccount | null> {
    const { data, error } = await this.db.auth.getUser(token);
    if (error || !data.user) return null;
    const metadata =
      data.user.user_metadata && typeof data.user.user_metadata === "object"
        ? (data.user.user_metadata as Record<string, unknown>)
        : {};
    return {
      id: data.user.id,
      email: data.user.email ?? null,
      display_name:
        textValue(metadata.display_name) ??
        textValue(metadata.full_name) ??
        null,
      phone: textValue(metadata.phone) ?? textValue(data.user.phone),
      metadata,
    };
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
    account: OperatorAccount,
    operatorId: string,
  ): Promise<unknown | null> {
    const { data, error } = await this.db
      .from("operators")
      .select(OPERATOR_COLUMNS)
      .eq("id", operatorId)
      .maybeSingle();
    if (error) throw error;
    if (!data) return null;
    return {
      id: data.id,
      display_name: account.display_name,
      phone: account.phone,
      upi_id: data.upi_id,
      status: data.status,
      created_at: data.created_at,
      email: account.email,
    };
  }

  async saveProfile(
    account: OperatorAccount,
    operatorId: string,
    input: OperatorProfileInput,
  ): Promise<unknown | null> {
    const { error: authError } = await this.db.auth.admin.updateUserById(
      account.id,
      {
        user_metadata: {
          ...account.metadata,
          display_name: input.display_name,
          phone: input.phone,
        },
      },
    );
    if (authError) throw authError;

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
      email: account.email,
    };
  }
}
