import type {
  Setting,
  SettingCreateFields,
  SettingStore,
  SettingValue,
} from "./types.ts";

const SETTING_COLUMNS = "key,int_value,text_value,updated_at";

function present(row: any): Setting {
  return {
    key: row.key,
    int_value: row.int_value,
    text_value: row.text_value,
    updated_at: row.updated_at,
  };
}

export class SettingService implements SettingStore {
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

  async list(): Promise<Setting[]> {
    const { data, error } = await this.db
      .from("setting")
      .select(SETTING_COLUMNS)
      .order("key");
    if (error) throw error;
    return (data ?? []).map(present);
  }

  async create(fields: SettingCreateFields): Promise<Setting | null> {
    const { data, error } = await this.db
      .from("setting")
      .insert({
        key: fields.key,
        int_value: fields.int_value ?? null,
        text_value: fields.text_value ?? null,
      })
      .select(SETTING_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data ? present(data) : null;
  }

  async update(key: string, fields: SettingValue): Promise<Setting | null> {
    const { data, error } = await this.db
      .from("setting")
      .update({
        int_value: fields.int_value ?? null,
        text_value: fields.text_value ?? null,
        updated_at: new Date().toISOString(),
      })
      .eq("key", key)
      .select(SETTING_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data ? present(data) : null;
  }
}
