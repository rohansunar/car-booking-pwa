import { z } from "zod";

export const vehicleFieldsSchema = z.object({
  plate_no: z.string().trim().min(1).max(20).transform((plate) => plate.toUpperCase()),
  seat_count: z.number().int().min(1).max(100),
});

export function validationDetails(issues: Array<{ path: PropertyKey[]; message: string }>) {
  return issues.map(({ path, message }) => ({ field: path.join("."), message }));
}
