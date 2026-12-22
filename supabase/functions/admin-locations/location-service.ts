import type {
  Location,
  LocationFields,
  LocationStore,
} from "./types.ts";

const LOCATION_COLUMNS = "id,name,created_at";

export class LocationService implements LocationStore {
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

  async list(): Promise<Location[]> {
    const { data, error } = await this.db
      .from("locations")
      .select(LOCATION_COLUMNS)
      .order("name");
    if (error) throw error;
    return (data ?? []).map((location: any) => ({
      id: location.id,
      name: location.name,
      created_at: location.created_at,
    }));
  }

  async create(fields: LocationFields): Promise<Location | null> {
    const { data, error } = await this.db
      .from("locations")
      .insert({ name: fields.name })
      .select(LOCATION_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data
      ? {
          id: data.id,
          name: data.name,
          created_at: data.created_at,
        }
      : null;
  }

  async update(
    locationId: string,
    fields: LocationFields,
  ): Promise<Location | null> {
    const { data, error } = await this.db
      .from("locations")
      .update({ ...fields })
      .eq("id", locationId)
      .select(LOCATION_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data
      ? {
          id: data.id,
          name: data.name,
          created_at: data.created_at,
        }
      : null;
  }

  async delete(locationId: string): Promise<boolean> {
    const { data, error } = await this.db
      .from("locations")
      .delete()
      .eq("id", locationId)
      .select("id")
      .maybeSingle();
    if (error) throw error;
    return Boolean(data);
  }
}
