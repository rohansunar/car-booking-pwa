import { z } from "zod";
import { isServiceDate } from "../_shared/request.ts";

const uuid = z
  .string()
  .refine(
    (value) =>
      /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
        value,
      ),
    "Must be a valid UUID.",
  );

export const createBookingSchema = z.object({
  trip_id: uuid,
  pickup_stop_id: uuid,
  dropoff_stop_id: uuid,
  travel_date: z
    .string()
    .refine(isServiceDate, "Must be a valid YYYY-MM-DD date."),
  seat_codes: z
    .array(z.string().trim().min(1, "Seat code cannot be empty.").max(20))
    .min(1)
    .max(100),
  customer_name: z.string().trim().min(1).max(120),
  customer_phone: z.string().trim().min(1).max(30),
  customer_email: z
    .string()
    .trim()
    .max(254)
    .email()
    .transform((email) => email.toLowerCase()),
});

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
