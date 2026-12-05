import { isUuid } from "../_shared/request.ts";
import type { BookingPaymentWriter, PaymentSubmission } from "./types.ts";

function parseSubmission(body: unknown): PaymentSubmission | null {
  if (!body || typeof body !== "object" || Array.isArray(body)) return null;
  const input = body as Record<string, unknown>;
  const transactionId = typeof input.upi_transaction_id === "string" ? input.upi_transaction_id.trim() : "";
  if (!isUuid(input.booking_id) || !/^[A-Za-z0-9/-]{6,64}$/.test(transactionId)) return null;
  return { booking_id: input.booking_id, upi_transaction_id: transactionId };
}

export async function handleSubmitBookingPayment(
  request: Request,
  writer: BookingPaymentWriter,
): Promise<Response> {
  if (request.method !== "POST") {
    return Response.json({ error: "Use POST to submit a booking payment reference." }, { status: 405 });
  }

  let input: PaymentSubmission | null;
  try {
    input = parseSubmission(await request.json());
  } catch {
    return Response.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!input) {
    return Response.json({ error: "Provide a valid booking_id and UPI transaction ID." }, { status: 400 });
  }

  try {
    const booking = await writer.submit(input);
    return Response.json({
      booking_id: booking.id,
      booking_status: booking.status,
      payment_status: booking.payment_status,
    });
  } catch (error) {
    console.error("submit-booking-payment failed:", error);
    const code = typeof error === "object" && error !== null && "code" in error
      ? String(error.code) : "";
    const message = typeof error === "object" && error !== null && "message" in error
      ? String(error.message) : "";
    if (code === "23505") {
      return Response.json({ error: "This UPI transaction ID has already been submitted." }, { status: 409 });
    }
    if (/not found/i.test(message)) return Response.json({ error: "Guest booking not found." }, { status: 404 });
    if (/expired|awaiting payment|no active seats/i.test(message)) {
      return Response.json({ error: message }, { status: 409 });
    }
    return Response.json({ error: "Unable to submit payment reference." }, { status: 500 });
  }
}
