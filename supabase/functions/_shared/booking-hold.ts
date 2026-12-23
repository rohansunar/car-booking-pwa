/**
 * Seat hold length in minutes. The database is the only source: the
 * `booking_hold_minutes` row in `setting` (see migration 20261224100000).
 */
export async function readBookingHoldMinutes(db: any): Promise<number> {
  const { data, error } = await db
    .from("setting")
    .select("int_value")
    .eq("key", "booking_hold_minutes")
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new Error("booking_hold_minutes is missing from setting.");
  return data.int_value as number;
}
