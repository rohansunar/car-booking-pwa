import type {
  LocationPoint,
  LocationPointFields,
  LocationPointStore,
} from "./types.ts";

const LOCATION_POINT_COLUMNS =
  "id,location_id,point_type,name,is_active,display_order,created_at";

export class LocationPointService implements LocationPointStore {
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

  async list(locationId?: string): Promise<LocationPoint[]> {
    let query = this.db
      .from("location_points")
      .select(LOCATION_POINT_COLUMNS)
      .order("point_type")
      .order("display_order")
      .order("name");
    if (locationId) {
      query = query.eq("location_id", locationId);
    }
    const { data, error } = await query;
    if (error) throw error;
    return (data ?? []).map((point: any) => ({
      id: point.id,
      location_id: point.location_id,
      point_type: point.point_type,
      name: point.name,
      is_active: point.is_active,
      display_order: point.display_order,
      created_at: point.created_at,
    }));
  }

  async create(fields: LocationPointFields): Promise<LocationPoint | null> {
    const { data, error } = await this.db
      .from("location_points")
      .insert({
        location_id: fields.location_id,
        point_type: fields.point_type,
        name: fields.name,
        is_active: fields.is_active ?? true,
        display_order: fields.display_order ?? 0,
      })
      .select(LOCATION_POINT_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data
      ? {
          id: data.id,
          location_id: data.location_id,
          point_type: data.point_type,
          name: data.name,
          is_active: data.is_active,
          display_order: data.display_order,
          created_at: data.created_at,
        }
      : null;
  }

  async update(
    locationPointId: string,
    fields: LocationPointFields,
  ): Promise<LocationPoint | null> {
    const { data, error } = await this.db
      .from("location_points")
      .update({ ...fields })
      .eq("id", locationPointId)
      .select(LOCATION_POINT_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    return data
      ? {
          id: data.id,
          location_id: data.location_id,
          point_type: data.point_type,
          name: data.name,
          is_active: data.is_active,
          display_order: data.display_order,
          created_at: data.created_at,
        }
      : null;
  }

  async delete(locationPointId: string): Promise<boolean> {
    const { data, error } = await this.db
      .from("location_points")
      .delete()
      .eq("id", locationPointId)
      .select("id")
      .maybeSingle();
    if (error) throw error;
    return Boolean(data);
  }
}
