import type { BookingPaymentWriter, PaymentSubmission } from "./types.ts";

export class BookingPaymentService implements BookingPaymentWriter {
  constructor(private readonly db: any) {}

  async submit(
    input: PaymentSubmission,
  ): Promise<{
    id: string;
    booking_number: string;
    status: string;
    payment_status: string;
  }> {
    const { data: booking, error: lookupError } = await this.db
      .from("bookings")
      .select("id,booked_by,status,payment_status,expires_at")
      .eq("id", input.booking_id)
      .maybeSingle();
    if (lookupError) throw lookupError;
    if (!booking || booking.booked_by !== null)
      throw new Error("guest booking not found");
    // Checked first: the release job cancels expired holds, and the caller
    // still needs to hear that the hold expired.
    if (
      booking.payment_status === "not_submitted" &&
      booking.expires_at &&
      new Date(booking.expires_at).getTime() <= Date.now()
    ) {
      throw new Error("booking payment hold expired");
    }
    if (
      booking.status !== "pending" ||
      booking.payment_status !== "not_submitted"
    ) {
      throw new Error("booking is not awaiting payment submission");
    }
    if (!booking.expires_at) {
      throw new Error("booking payment hold expired");
    }

    const { data: seats, error: seatsError } = await this.db
      .from("booking_seats")
      .select("id")
      .eq("booking_id", input.booking_id)
      .eq("active", true)
      .limit(1);
    if (seatsError) throw seatsError;
    if (!seats?.length) throw new Error("booking has no active seats");

    // Keep the eligibility check in the update to avoid confirming a concurrently changed booking.
    const { data, error } = await this.db
      .from("bookings")
      .update({
        upi_transaction_id: input.upi_transaction_id,
        payment_status: "submitted",
        status: "confirmed",
        expires_at: null,
      })
      .eq("id", input.booking_id)
      .is("booked_by", null)
      .eq("status", "pending")
      .eq("payment_status", "not_submitted")
      .gt("expires_at", new Date().toISOString())
      .select("id,booking_number,status,payment_status")
      .maybeSingle();
    if (error) throw error;
    if (!data)
      throw new Error("booking is no longer awaiting payment submission");

    const { error: auditError } = await this.db.from("audit_log").insert({
      actor_id: null,
      action: "booking.payment_submitted",
      entity: "booking",
      entity_id: input.booking_id,
      detail: { payment_status: "submitted" },
    });
    if (auditError)
      console.error("Unable to write payment submission audit:", auditError);
    return data;
  }
}
