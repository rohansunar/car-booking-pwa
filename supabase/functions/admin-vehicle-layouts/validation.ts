import { z } from "zod";

export const layoutFieldsSchema = z.object({
  name: z.string().trim().min(1).max(100),
  seat_count: z.coerce.number().int().min(1).max(100),
  seat_rows: z.array(z.array(z.string().trim().min(1).max(10)).min(1)).min(1),
});

export const layoutPatchSchema = z.object({
  name: z.string().trim().min(1).max(100).optional(),
  seat_count: z.coerce.number().int().min(1).max(100).optional(),
  seat_rows: z
    .array(z.array(z.string().trim().min(1).max(10)).min(1))
    .min(1)
    .optional(),
});

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}

export function validImage(file: FormDataEntryValue | null): file is File {
  return (
    file instanceof File &&
    file.size > 0 &&
    file.size <= 5 * 1024 * 1024 &&
    ["image/jpeg", "image/png", "image/webp"].includes(file.type)
  );
}
