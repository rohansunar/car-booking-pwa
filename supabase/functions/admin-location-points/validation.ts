import { z } from "zod";

export const locationPointCreateSchema = z.object({
  location_id: z.string().uuid("Select a valid location."),
  point_type: z.enum(["pickup", "dropoff", "both"]),
  name: z.string().trim().min(1, "Point name is required.").max(120),
  is_active: z.boolean().default(true),
  display_order: z.coerce.number().int().min(0).default(0),
});

export const locationPointPatchSchema = z
  .object({
    location_id: z.string().uuid().optional(),
    point_type: z.enum(["pickup", "dropoff", "both"]).optional(),
    name: z.string().trim().min(1).max(120).optional(),
    is_active: z.boolean().optional(),
    display_order: z.coerce.number().int().min(0).optional(),
  })
  .refine(
    (fields) => Object.keys(fields).length > 0,
    "Provide at least one field to update.",
  );

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
