export type BookingContact = { name: string | null; phone: string | null; email: string | null };

/** Contact details by booking id, filled from the customer account where needed. */
export async function bookingContacts(db: any, bookingIds: string[]): Promise<Map<string, BookingContact>> {
  if (!bookingIds.length) return new Map();
  const { data, error } = await db.rpc("booking_contacts", { p_booking_ids: bookingIds });
  if (error) throw error;
  return new Map(
    (data ?? []).map((row: BookingContact & { booking_id: string }) => [row.booking_id, row]),
  );
}
