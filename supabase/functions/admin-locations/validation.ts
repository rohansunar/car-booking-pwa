import { z } from "zod";

export const locationCreateSchema = z.object({
  name: z.string().trim().min(1, "Location name is required.").max(120),
});

export const locationPatchSchema = z
  .object({
    name: z.string().trim().min(1).max(120).optional(),
  })
  .refine(
    (fields) => Object.keys(fields).length > 0,
    "Provide at least one location field to update.",
  );

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
