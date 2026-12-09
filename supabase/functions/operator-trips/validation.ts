import { z } from "zod";

const nullableTime = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d+)?){0,1}$/).nullable();
const nullableDate = z.string().date().nullable();

const tripFieldSchema = z.object({
  origin: z.string().trim().min(1).max(150),
  destination: z.string().trim().min(1).max(150),
  departs_at: z.string().datetime({ offset: true }).nullable(),
  arrives_at: z.string().datetime({ offset: true }).nullable(),
  departure_time: nullableTime,
  arrival_time: nullableTime,
  operating_days: z.array(z.number().int().min(1).max(7)).min(1)
    .refine((days) => new Set(days).size === days.length, "Days must be unique.").nullable(),
  service_start_date: nullableDate,
  service_end_date: nullableDate,
  time_zone: z.string().trim().min(1).max(100),
  status: z.enum(["draft", "scheduled", "completed", "cancelled"]),
  driver_user_id: z.string().uuid().nullable(),
});

export const tripFieldsSchema = tripFieldSchema.superRefine((trip, ctx) => {
  const oneTime = trip.operating_days === null
    && trip.departs_at !== null && trip.arrives_at !== null
    && trip.departure_time === null && trip.arrival_time === null;
  const recurring = trip.operating_days !== null
    && trip.departs_at === null && trip.arrives_at === null
    && trip.departure_time !== null && trip.arrival_time !== null;

  if (!oneTime && !recurring) {
    const hasTimestamps = trip.departs_at !== null || trip.arrives_at !== null;
    const hasRecurringFields = trip.operating_days !== null
      || trip.departure_time !== null || trip.arrival_time !== null;

    if (hasTimestamps && hasRecurringFields) {
      for (const field of ["operating_days", "departure_time", "arrival_time"] as const) {
        if (trip[field] !== null) {
          ctx.addIssue({
            code: "custom",
            path: [field],
            message: "Set this field to null when using departs_at and arrives_at for a one-time trip.",
          });
        }
      }
      for (const field of ["departs_at", "arrives_at"] as const) {
        if (trip[field] !== null) {
          ctx.addIssue({
            code: "custom",
            path: [field],
            message: "Set this field to null when using departure_time, arrival_time, and operating_days for a recurring trip.",
          });
        }
      }
    } else if (hasTimestamps) {
      const missingFields = (["departs_at", "arrives_at"] as const).filter((field) => trip[field] === null);
      for (const field of missingFields) {
        ctx.addIssue({
          code: "custom",
          path: [field],
          message: "Required for a one-time trip.",
        });
      }
    } else if (hasRecurringFields) {
      const missingFields = (["operating_days", "departure_time", "arrival_time"] as const)
        .filter((field) => trip[field] === null);
      for (const field of missingFields) {
        ctx.addIssue({
          code: "custom",
          path: [field],
          message: "Required for a recurring trip.",
        });
      }
    } else {
      ctx.addIssue({
        code: "custom",
        path: ["departs_at"],
        message: "Provide departs_at and arrives_at for a one-time trip, or set operating_days, departure_time, and arrival_time for a recurring trip.",
      });
    }
  }
  if (trip.service_start_date && trip.service_end_date && trip.service_end_date < trip.service_start_date) {
    ctx.addIssue({ code: "custom", path: ["service_end_date"], message: "Must be on or after service_start_date." });
  }
});

// PATCH accepts any non-empty subset; database constraints validate the merged trip.
export const tripPatchSchema = tripFieldSchema.partial().refine(
  (fields) => Object.keys(fields).length > 0,
  "Provide at least one trip field to update.",
);

export function validationDetails(issues: Array<{ path: PropertyKey[]; message: string }>) {
  return issues.map(({ path, message }) => ({ field: path.join("."), message }));
}
