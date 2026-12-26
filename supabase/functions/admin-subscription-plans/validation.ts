import { z } from "zod";

const planFields = {
  name: z.string().trim().min(1, "Enter a plan name.").max(60),
  months: z.number().int("Months must be a whole number.").min(1).max(60),
  base_price: z.number().min(0, "Price cannot be negative.").max(1_000_000),
  discount_percent: z.number().min(0, "Discount must be 0 to 100.").max(100, "Discount must be 0 to 100."),
  is_active: z.boolean(),
};

export const planCreateSchema = z.object({
  ...planFields,
  discount_percent: planFields.discount_percent.default(0),
  is_active: planFields.is_active.default(true),
});

export const planPatchSchema = z
  .object(planFields)
  .partial()
  .refine((value) => Object.keys(value).length > 0, "Provide at least one field to change.");
