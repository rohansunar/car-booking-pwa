import { paymentSubmissionSchema, validationDetails } from "./validation.ts";
import type { BookingPaymentWriter } from "./types.ts";

export async function handleSubmitBookingPayment(
  request: Request,
  writer: BookingPaymentWriter,
): Promise<Response> {
  if (request.method !== "POST") {
    return Response.json(
      { error: "Use POST to submit a booking payment reference." },
      { status: 405 },
    );
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return Response.json(
      { error: "Request body must be valid JSON." },
      { status: 400 },
    );
  }
  const parsed = paymentSubmissionSchema.safeParse(body);
  if (!parsed.success) {
    return Response.json(
      {
        error: "Invalid payment submission details.",
        details: validationDetails(parsed.error.issues),
      },
      { status: 400 },
    );
  }

  try {
    const booking = await writer.submit(parsed.data);
    return Response.json({
      booking_id: booking.id,
      booking_number: String(booking.booking_number),
      booking_status: booking.status,
      payment_status: booking.payment_status,
    });
  } catch (error) {
    console.error("submit-booking-payment failed:", error);
    const code =
      typeof error === "object" && error !== null && "code" in error
        ? String(error.code)
        : "";
    const message =
      typeof error === "object" && error !== null && "message" in error
        ? String(error.message)
        : "";
    if (code === "23505") {
      return Response.json(
        { error: "This UPI transaction ID has already been submitted." },
        { status: 409 },
      );
    }
    if (/not found/i.test(message))
      return Response.json(
        { error: "Guest booking not found." },
        { status: 404 },
      );
    if (/expired|awaiting payment|no active seats/i.test(message)) {
      return Response.json({ error: message }, { status: 409 });
    }
    return Response.json(
      { error: "Unable to submit payment reference." },
      { status: 500 },
    );
  }
}
