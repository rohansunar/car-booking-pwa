import { z } from "zod";

const referencePattern = /^[A-HJ-NP-Z2-9]{8}$/;

export const findBookingQuerySchema = z.object({
  reference: z.preprocess(
    (value) => (typeof value === "string" ? value.trim().toUpperCase() : value),
    z
      .string()
      .regex(referencePattern, "Must be a valid 8-character booking reference."),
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
