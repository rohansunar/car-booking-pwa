import type { BookingPaymentWriter, PaymentSubmission } from "./types.ts";

export class BookingPaymentService implements BookingPaymentWriter {
  constructor(private readonly db: any) {}

  async submit(input: PaymentSubmission): Promise<{ id: string; status: string; payment_status: string }> {
    const { data: bookingId, error } = await this.db.rpc("submit_guest_booking_payment", {
      p_booking: input.booking_id,
      p_utr: input.upi_transaction_id,
    });
    if (error) throw error;

    const { data, error: bookingError } = await this.db.from("bookings")
      .select("id,status,payment_status").eq("id", bookingId).single();
    if (bookingError) throw bookingError;
    return data;
  }
}
