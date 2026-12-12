import { z } from "zod";
import { dateInTimeZone } from "../_shared/recurrence.ts";

export const searchRoutesSchema = z
  .object({
    from: z
      .string()
      .trim()
      .min(1, "Required.")
      .max(120, "Must be 120 characters or fewer."),
    to: z
      .string()
      .trim()
      .min(1, "Required.")
      .max(120, "Must be 120 characters or fewer."),
    travelDate: z.string().date(),
    minSeats: z.coerce.number().int().min(1).max(100),
    timeZone: z
      .string()
      .trim()
      .min(1)
      .max(100)
      .default("Asia/Kolkata")
      .refine((timeZone) => {
        try {
          new Intl.DateTimeFormat("en-US", { timeZone });
          return true;
        } catch {
          return false;
        }
      }, "Must be a valid IANA timezone."),
  })
  .superRefine(({ travelDate, timeZone }, ctx) => {
    if (travelDate < dateInTimeZone(new Date().toISOString(), timeZone)) {
      ctx.addIssue({
        code: "custom",
        path: ["travelDate"],
        message: "Cannot be in the past.",
      });
    }
  });

export type ValidatedSearchInput = z.infer<typeof searchRoutesSchema>;

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
