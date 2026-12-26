import { z } from "zod";

export const vehicleFieldsSchema = z.object({
  plate_no: z
    .string()
    .trim()
    .min(1)
    .max(20)
    .transform((plate) => plate.toUpperCase()),
  vehicle_layout_id: z.string().uuid(),
  // Operators may save a draft or submit it for review. Review outcomes are
  // controlled by platform staff and cannot be set through this endpoint.
  status: z.enum(["draft", "pending"]).optional(),
});

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}

// Operators switch bookings on and off with this body; they cannot set any other status.
export const bookingStatusSchema = z.object({
  accepting_bookings: z.boolean(),
});
