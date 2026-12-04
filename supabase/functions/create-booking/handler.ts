import { isServiceDate, isUuid } from "../_shared/request.ts";
import type { BookingWriter, CreateBookingInput } from "./types.ts";

function parseBookingInput(body: unknown): CreateBookingInput | null {
  if (!body || typeof body !== "object" || Array.isArray(body)) return null;
  const value = body as Record<string, unknown>;
  const name = typeof value.customer_name === "string" ? value.customer_name.trim() : "";
  const phone = typeof value.customer_phone === "string" ? value.customer_phone.trim() : "";
  const email = typeof value.customer_email === "string" ? value.customer_email.trim().toLowerCase() : "";
  if (!isUuid(value.trip_id) || !isUuid(value.pickup_stop_id) || !isUuid(value.dropoff_stop_id)
    || !isServiceDate(value.travel_date) || !Array.isArray(value.seat_codes)
    || value.seat_codes.length < 1 || value.seat_codes.length > 100
    || !value.seat_codes.every((seat) => typeof seat === "string" && seat.trim().length > 0 && seat.length <= 20)
    || !name || name.length > 120 || !phone || phone.length > 30
    || !email || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;

  return {
    trip_id: value.trip_id,
    pickup_stop_id: value.pickup_stop_id,
    dropoff_stop_id: value.dropoff_stop_id,
    travel_date: value.travel_date,
    seat_codes: value.seat_codes.map((seat) => (seat as string).trim()),
    customer_name: name,
    customer_phone: phone,
    customer_email: email,
  };
}

export async function handleCreateBooking(request: Request, writer: BookingWriter): Promise<Response> {
  if (request.method !== "POST") {
    return Response.json({ error: "Use POST to create a booking." }, { status: 405 });
  }

  let input: CreateBookingInput | null;
  try {
    input = parseBookingInput(await request.json());
  } catch {
    return Response.json({ error: "Request body must be valid JSON." }, { status: 400 });
  }
  if (!input) {
    return Response.json({ error: "Provide trip, pickup, drop-off, travel date, seats, and valid customer details." }, { status: 400 });
  }

  try {
    const booking = await writer.create(input);
    return Response.json({
      booking_id: booking.id,
      status: booking.status,
      payment_status: booking.payment_status,
      total_amount: booking.total_amount,
    }, { status: 201 });
  } catch (error) {
    console.error("create-booking failed:", error);
    const message = typeof error === "object" && error !== null && "message" in error
      ? String(error.message) : "";
    if (/already booked|not bookable|invalid|duplicate seats|not bookable|does not operate|service date|fare is not configured|missing one or more segments/i.test(message)) {
      return Response.json({ error: message }, { status: 409 });
    }
    return Response.json({ error: "Unable to create booking." }, { status: 500 });
  }
}
