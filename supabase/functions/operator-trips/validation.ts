import { z } from "zod";

const tripFieldSchema = z.object({
  departs_at: z.string().datetime({ offset: true }).nullable(),
  arrives_at: z.string().datetime({ offset: true }).nullable(),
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

export const tripFieldsSchema = tripFieldSchema.superRefine((trip, ctx) => {
  // One-time trips carry timestamps; recurring trips take their times from trip stops.
  const isRecurring = trip.operating_days !== null;
  for (const field of ["departs_at", "arrives_at"] as const) {
    if (isRecurring === (trip[field] === null)) continue;
    ctx.addIssue({
      code: "custom",
      path: [field],
      message: isRecurring
        ? "Set this field to null for a recurring trip."
        : "Required for a one-time trip.",
    });
  }
});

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
