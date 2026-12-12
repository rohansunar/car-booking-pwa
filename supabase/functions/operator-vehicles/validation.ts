import { z } from "zod";

export const vehicleFieldsSchema = z.object({
  plate_no: z.string().trim().min(1).max(20).transform((plate) => plate.toUpperCase()),
  vehicle_layout_id: z.string().uuid(),
});

export function validationDetails(issues: Array<{ path: PropertyKey[]; message: string }>) {
  return issues.map(({ path, message }) => ({ field: path.join("."), message }));
}
