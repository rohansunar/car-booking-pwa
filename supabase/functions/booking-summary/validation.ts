import { z } from "zod";
import { isServiceDate, isUuid } from "../_shared/request.ts";

const uuid = z.string().refine(isUuid, "Must be a valid UUID.");

// Same contract as create-booking, so the page can send one request body to
// both endpoints.
export const bookingSummarySchema = z.object({
  trip_id: uuid,
  pickup_stop_id: uuid,
  dropoff_stop_id: uuid,
  pickup_point_id: uuid,
  dropoff_point_id: uuid,
  travel_date: z.string().refine(isServiceDate, "Must be a valid YYYY-MM-DD date."),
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
