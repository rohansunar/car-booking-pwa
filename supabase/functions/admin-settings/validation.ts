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

const UPI_VPA = /^[A-Za-z0-9.\-_]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}$/;

const settingText = z.string().trim().min(1, "Enter a value.").max(200, "Value is too long.");

// Exactly one of int_value / text_value. Text keys with a known format are checked here.
const settingValueShape = z
  .object({ int_value: settingValue.optional(), text_value: settingText.optional() })
  .refine(
    (value) => (value.int_value === undefined) !== (value.text_value === undefined),
    "Provide either int_value or text_value.",
  );

export const settingCreateSchema = z
  .object({ key: settingKey, int_value: settingValue.optional(), text_value: settingText.optional() })
  .refine(
    (value) => (value.int_value === undefined) !== (value.text_value === undefined),
    "Provide either int_value or text_value.",
  )
  .superRefine((value, ctx) => checkKnownText(value.key, value.text_value, ctx));

export const settingPatchSchema = settingValueShape;

/** The subscription payee is a UPI ID; reject anything else before it reaches a QR code. */
export function checkKnownText(
  key: string,
  text: string | undefined,
  ctx: z.RefinementCtx,
) {
  if (key === "subscription_upi_id" && text !== undefined && !UPI_VPA.test(text))
    ctx.addIssue({ code: "custom", path: ["text_value"], message: "Enter a valid UPI ID, like name@bank." });
}

export function validationDetails(
  issues: Array<{ path: PropertyKey[]; message: string }>,
) {
  return issues.map(({ path, message }) => ({
    field: path.join("."),
    message,
  }));
}
