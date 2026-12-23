import { z } from "zod";

const settingKey = z
  .string()
  .trim()
  .regex(
    /^[a-z][a-z0-9_]{0,63}$/,
    "Key must start with a lowercase letter and use lowercase letters, numbers, or underscores.",
  );

const settingValue = z
  .number("Enter a whole number.")
  .int("Enter a whole number.")
  .min(1, "Value must be between 1 and 120.")
  .max(120, "Value must be between 1 and 120.");

export const settingCreateSchema = z.object({
  key: settingKey,
  int_value: settingValue,
});

export const settingPatchSchema = z.object({
  int_value: settingValue,
});

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
