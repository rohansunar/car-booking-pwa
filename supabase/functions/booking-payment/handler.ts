import { isUuid } from "../_shared/request.ts";
import { PaymentError, type BookingPaymentReader } from "./types.ts";

// The response carries the payee's UPI ID and a payable amount, so it must never be cached.
const headers = { "Cache-Control": "no-store" };

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers });
}

export async function handleBookingPayment(
  request: Request,
  reader: BookingPaymentReader,
): Promise<Response> {
  if (request.method !== "GET") return json({ error: "Use GET to get booking payment details." }, 405);

  const bookingId = new URL(request.url).searchParams.get("booking_id");
  if (!isUuid(bookingId))
    return json(
      {
        error: "Invalid booking details.",
        details: [{ field: "booking_id", message: "Must be a valid UUID." }],
      },
      400,
    );

  try {
    return json(await reader.get({ booking_id: bookingId }));
  } catch (error) {
    if (error instanceof PaymentError) return json({ error: error.message }, error.status);
    console.error("booking-payment failed:", error);
    return json({ error: "Unable to prepare the payment request." }, 500);
  }
}
