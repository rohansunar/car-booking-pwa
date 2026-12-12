import { z } from "zod";

const stopOrder = z.number().int().positive();
const seatCode = z
  .string()
  .trim()
  .min(1)
  .max(10)
  .transform((value) => value.toUpperCase());
const price = z
  .number()
  .finite()
  .min(0)
  .max(99_999_999.99)
  .refine(
    (value) => Number.isInteger(value * 100),
    "Price can have at most two decimal places.",
  );

export const createFareSchema = z
  .object({
    from_stop_order: stopOrder,
    to_stop_order: stopOrder,
    seat_code: seatCode,
    price,
  })
  .refine((fare) => fare.to_stop_order > fare.from_stop_order, {
    path: ["to_stop_order"],
    message: "Must be greater than from_stop_order.",
  });

export const updateFareSchema = z.object({ price });

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
