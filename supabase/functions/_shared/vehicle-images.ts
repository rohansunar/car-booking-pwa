/** Storage bucket holding vehicle and seat layout images (public read). */
export const VEHICLE_LAYOUT_IMAGE_BUCKET = "vehicle-layout-images";

/**
 * Served when a layout has no vehicle image. Upload it with
 * scripts/upload-default-vehicle-image.mjs; the file must exist at this path.
 */
export const DEFAULT_VEHICLE_IMAGE_PATH = "defaults/vehicle.jpg";

/** Returns the stored path, or the default image path when none is set. */
export function vehicleImagePathOrDefault(path: string | null | undefined): string {
  return path || DEFAULT_VEHICLE_IMAGE_PATH;
}

/** Public URL of a vehicle image, falling back to the default image. */
export function vehicleImageUrl(db: any, path: string | null | undefined): string {
  return db.storage
    .from(VEHICLE_LAYOUT_IMAGE_BUCKET)
    .getPublicUrl(vehicleImagePathOrDefault(path)).data.publicUrl;
}
