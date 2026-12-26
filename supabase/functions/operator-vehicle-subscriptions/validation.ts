import { z } from "zod";

export const subscribeSchema = z.object({
  vehicle_id: z.string().uuid("Must be a valid UUID."),
  plan_id: z.string().uuid("Must be a valid UUID."),
});

// Same rule as submit-booking-payment.
export const paymentSubmissionSchema = z.object({
  upi_transaction_id: z
    .string()
    .trim()
    .regex(/^[A-Za-z0-9/-]{6,64}$/, "Must be 6 to 64 letters, numbers, slashes, or hyphens."),
});
