import { z } from "zod";
import type { TripStopFields } from "./types.ts";

const nullableTimestamp = z.string().datetime({ offset: true }).nullable();
const nullableTime = z
  .string()
  .regex(/^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d+)?){0,1}$/)
  .nullable();

export const tripStopFieldsSchema = z.object({
  location_id: z.string().uuid(),
  arrives_at: nullableTimestamp,
  departs_at: nullableTimestamp,
  arrives_time: nullableTime,
  departs_time: nullableTime,
});

export const stopPointsSchema = z.object({
  point_ids: z.array(z.string().uuid()).max(100),
});

export function tripStopScheduleIssues(
  fields: TripStopFields,
  isRecurring: boolean,
) {
  const issues: Array<{ field: keyof TripStopFields; message: string }> = [];
  const timestampFields = ["arrives_at", "departs_at"] as const;
  const timeFields = ["arrives_time", "departs_time"] as const;
  const expectedFields = isRecurring ? timeFields : timestampFields;
  const unusedFields = isRecurring ? timestampFields : timeFields;
  const hasExpectedTime = expectedFields.some(
    (field) => fields[field] !== null,
  );

  for (const field of unusedFields) {
    if (fields[field] !== null) {
      issues.push({
        field,
        message: `Set ${field} to null for a ${isRecurring ? "recurring" : "one-time"} trip.`,
      });
    }
  }
  if (
    fields.arrives_at !== null &&
    fields.departs_at !== null &&
    Date.parse(fields.departs_at) < Date.parse(fields.arrives_at)
  ) {
    issues.push({
      field: "departs_at",
      message: "Departure cannot be before arrival.",
    });
  }
  if (!hasExpectedTime) {
    issues.push({
      field: expectedFields[0],
      message: `Provide an arrival or departure ${isRecurring ? "time" : "timestamp"} for this stop.`,
    });
  }
  return issues;
}

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
