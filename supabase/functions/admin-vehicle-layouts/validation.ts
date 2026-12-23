import { z } from "zod";

const positionSchema = z.enum(["window", "middle", "aisle", "none"]);
const facingSchema = z.enum(["forward", "backward", "left", "right"]);

const cellSchema = z.discriminatedUnion("type", [
  z.object({
    type: z.literal("seat"),
    code: z.string().trim().min(1).max(10),
    position: positionSchema.default("none"),
    facing: facingSchema.default("forward"),
  }),
  z.object({
    type: z.literal("driver"),
    facing: facingSchema.default("forward"),
  }),
  z.object({ type: z.literal("space") }),
]);

// Matches the database check: at least one seat, and every seat code unique.
export const seatMapSchema = z
  .object({ rows: z.array(z.array(cellSchema)).min(1) })
  .superRefine((map, context) => {
    const codes = map.rows.flatMap((row) =>
      row.flatMap((cell) => (cell.type === "seat" ? [cell.code] : [])),
    );
    if (codes.length === 0)
      context.addIssue({ code: "custom", path: ["rows"], message: "Add at least one seat." });
    if (new Set(codes).size !== codes.length)
      context.addIssue({ code: "custom", path: ["rows"], message: "Seat codes must be unique." });
  });

export const layoutFieldsSchema = z.object({
  name: z.string().trim().min(1).max(100),
  seat_count: z.coerce.number().int().min(1).max(100),
  seat_map: seatMapSchema,
});

export const layoutPatchSchema = z.object({
  name: z.string().trim().min(1).max(100).optional(),
  seat_count: z.coerce.number().int().min(1).max(100).optional(),
  seat_map: seatMapSchema.optional(),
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
