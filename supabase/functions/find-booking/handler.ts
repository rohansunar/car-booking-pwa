import { corsHeaders } from "../_shared/cors.ts";
import type { FindBookingReader } from "./types.ts";
import { findBookingQuerySchema, validationDetails } from "./validation.ts";

// The response includes a customer's trip and seat details, so it must never be cached.
const headers = { ...corsHeaders, "Cache-Control": "no-store" };

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers });
}

export async function handleFindBooking(
  request: Request,
  reader: FindBookingReader,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers });
  if (request.method !== "GET")
    return json({ error: "Use GET to find a booking." }, 405);

  const reference = new URL(request.url).searchParams.get("reference");
  const parsed = findBookingQuerySchema.safeParse({ reference });
  if (!parsed.success)
    return json(
      {
        error: "Invalid booking reference.",
        details: validationDetails(parsed.error.issues),
      },
      400,
    );

  try {
    const booking = await reader.find(parsed.data.reference);
    if (!booking)
      return json(
        { error: "Booking not found. Check the booking reference and try again." },
        404,
      );
    return json({ booking });
  } catch (error) {
    console.error("find-booking failed:", error);
    return json({ error: "Unable to find the booking." }, 500);
  }
}
