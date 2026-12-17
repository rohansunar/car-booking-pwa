import { z } from "zod";

const tripFieldSchema = z.object({
  operating_days: z
    .array(z.number().int().min(1).max(7))
    .min(1)
    .refine(
      (days) => new Set(days).size === days.length,
      "Days must be unique.",
    )
    .nullable(),
  time_zone: z.string().trim().min(1).max(100),
});

export const tripFieldsSchema = tripFieldSchema;

// PATCH accepts any non-empty subset; database constraints validate the merged trip.
export const tripPatchSchema = tripFieldSchema
  .partial()
  .refine(
    (fields) => Object.keys(fields).length > 0,
    "Provide at least one trip field to update.",
  );

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
