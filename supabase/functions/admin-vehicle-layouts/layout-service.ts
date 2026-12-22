import {
  VEHICLE_LAYOUT_IMAGE_BUCKET,
  vehicleImageUrl,
} from "../_shared/vehicle-images.ts";
import type {
  AdminVehicleLayoutStore,
  LayoutImages,
  VehicleLayoutFields,
} from "./types.ts";

const BUCKET = VEHICLE_LAYOUT_IMAGE_BUCKET;
const LAYOUT_COLUMNS =
  "id,name,seat_count,seat_rows,vehicle_image_path,seat_layout_image_path";

export class AdminVehicleLayoutService implements AdminVehicleLayoutStore {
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
      .from("vehicle_layouts")
      .select(LAYOUT_COLUMNS)
      .order("seat_count");
    if (error) throw error;
    return (data ?? []).map((layout: any) => this.withImageUrls(layout));
  }

  async create(
    fields: VehicleLayoutFields,
    images: LayoutImages,
  ): Promise<unknown> {
    const paths = await this.uploadImages(images);
    const { data, error } = await this.db
      .from("vehicle_layouts")
      .insert({ ...fields, ...paths })
      .select(LAYOUT_COLUMNS)
      .single();
    if (error) {
      await this.removePaths(Object.values(paths));
      throw error;
    }
    return this.withImageUrls(data);
  }

  async update(
    layoutId: string,
    fields: Partial<VehicleLayoutFields>,
    images: LayoutImages,
  ): Promise<unknown | null> {
    const { data: current, error: currentError } = await this.db
      .from("vehicle_layouts")
      .select(LAYOUT_COLUMNS)
      .eq("id", layoutId)
      .maybeSingle();
    if (currentError) throw currentError;
    if (!current) return null;
    const paths = await this.uploadImages(images);
    const { data, error } = await this.db
      .from("vehicle_layouts")
      .update({ ...fields, ...paths })
      .eq("id", layoutId)
      .select(LAYOUT_COLUMNS)
      .maybeSingle();
    if (error) {
      await this.removePaths(Object.values(paths));
      throw error;
    }
    if (data) {
      await this.removePaths(
        Object.keys(paths).map((key) => current[key] as string | null),
      );
      return this.withImageUrls(data);
    }
    await this.removePaths(Object.values(paths));
    return null;
  }

  async remove(layoutId: string): Promise<boolean> {
    const { data: current, error: currentError } = await this.db
      .from("vehicle_layouts")
      .select(LAYOUT_COLUMNS)
      .eq("id", layoutId)
      .maybeSingle();
    if (currentError) throw currentError;
    if (!current) return false;
    const { data, error } = await this.db
      .from("vehicle_layouts")
      .delete()
      .eq("id", layoutId)
      .select("id")
      .maybeSingle();
    if (error) throw error;
    if (!data) return false;
    await this.removePaths([
      current.vehicle_image_path,
      current.seat_layout_image_path,
    ]);
    return true;
  }

  private async uploadImages(
    images: LayoutImages,
  ): Promise<Record<string, string>> {
    const paths: Record<string, string> = {};
    for (const [field, file] of [
      ["vehicle_image_path", images.vehicle_image],
      ["seat_layout_image_path", images.seat_layout_image],
    ] as const) {
      if (!file) continue;
      const extension =
        file.type === "image/jpeg" ? "jpg" : file.type.split("/")[1];
      const path = `${crypto.randomUUID()}.${extension}`;
      const { error } = await this.db.storage
        .from(BUCKET)
        .upload(path, file, { contentType: file.type, upsert: false });
      if (error) {
        await this.removePaths(Object.values(paths));
        throw error;
      }
      paths[field] = path;
    }
    return paths;
  }

  private async removePaths(
    paths: Array<string | null | undefined>,
  ): Promise<void> {
    const existing = paths.filter((path): path is string => Boolean(path));
    if (!existing.length) return;
    const { error } = await this.db.storage.from(BUCKET).remove(existing);
    if (error) console.error("Unable to remove vehicle layout images:", error);
  }

  private withImageUrls(layout: any): unknown {
    const storage = this.db.storage.from(BUCKET);
    return {
      ...layout,
      // The default image applies when a layout has no vehicle photo.
      vehicle_image_url: vehicleImageUrl(this.db, layout.vehicle_image_path),
      seat_layout_image_url: layout.seat_layout_image_path
        ? storage.getPublicUrl(layout.seat_layout_image_path).data.publicUrl
        : null,
    };
  }
}
