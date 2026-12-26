import { z } from "zod";

const operatingDays = z
  .array(z.number().int().min(1).max(7))
  .min(1)
  .refine((days) => new Set(days).size === days.length, "Days must be unique.");
const timeZone = z.string().trim().min(1).max(100);
const EVERY_DAY = [1, 2, 3, 4, 5, 6, 7];

// New trips always repeat, every day unless days are chosen.
export const tripFieldsSchema = z.object({
  operating_days: operatingDays.default(EVERY_DAY),
  time_zone: timeZone,
});

// PATCH accepts any non-empty subset; database constraints validate the merged trip.
// Built without the create default, which would otherwise reset the days on every PATCH.
export const tripPatchSchema = z
  .object({ operating_days: operatingDays, time_zone: timeZone })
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
