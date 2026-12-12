import { z } from "zod";

export const paymentSubmissionSchema = z.object({
  booking_id: z
    .string()
    .refine(
      (value) =>
        /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
          value,
        ),
      "Must be a valid UUID.",
    ),
  upi_transaction_id: z
    .string()
    .trim()
    .regex(
      /^[A-Za-z0-9/-]{6,64}$/,
      "Must be 6 to 64 letters, numbers, slashes, or hyphens.",
    ),
});

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
