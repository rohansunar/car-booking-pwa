import { z } from "zod";

export const operatorProfileSchema = z.object({
  display_name: z.string().trim().min(1).max(120),
  phone: z
    .string()
    .trim()
    .max(32)
    .transform((value) => value || null)
    .nullable(),
  upi_id: z
    .string()
    .trim()
    .max(100)
    .transform((value) => value || null)
    .nullable(),
});

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
