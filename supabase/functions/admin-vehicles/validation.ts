import { z } from "zod";

export const adminVehiclePatchSchema = z
  .object({
    plate_no: z
      .string()
      .trim()
      .min(1)
      .max(20)
      .transform((plate) => plate.toUpperCase())
      .optional(),
    vehicle_layout_id: z.string().uuid().optional(),
    status: z
      .enum(["draft", "pending", "approved", "active", "suspended"])
      .optional(),
  })
  .refine(
    (fields) => Object.keys(fields).length > 0,
    "Provide at least one vehicle field to update.",
  );

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
