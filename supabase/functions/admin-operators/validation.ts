import { z } from "zod";

export const operatorCreateSchema = z.object({
  owner_id: z
    .string()
    .uuid("Owner profile ID must be a valid UUID.")
    .min(1, "Owner profile ID is required."),
  upi_id: z.string().trim().max(100, "UPI ID is too long.").optional(),
  status: z
    .enum(["pending", "approved", "suspended"])
    .default("pending"),
});

export const operatorPatchSchema = z
  .object({
    upi_id: z.string().trim().max(100, "UPI ID is too long.").optional(),
    status: z.enum(["pending", "approved", "suspended"]).optional(),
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
