import { bookingSummarySchema, validationDetails } from "./validation.ts";
import { SummaryError, type BookingSummaryReader } from "./types.ts";

// The response echoes the customer's details, so it must never be cached.
const headers = { "Cache-Control": "no-store" };

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers });
}

export async function handleBookingSummary(
  request: Request,
  reader: BookingSummaryReader,
): Promise<Response> {
  if (request.method !== "POST")
    return json({ error: "Use POST to get a booking summary." }, 405);

  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return json({ error: "Request body must be valid JSON." }, 400);
  }
  const parsed = bookingSummarySchema.safeParse(body);
  if (!parsed.success) {
    return json(
      {
        error: "Invalid booking details.",
        details: validationDetails(parsed.error.issues),
      },
      400,
    );
  }

  try {
    return json({ summary: await reader.get(parsed.data) });
  } catch (error) {
    if (error instanceof SummaryError) return json({ error: error.message }, error.status);
    console.error("booking-summary failed:", error);
    return json({ error: "Unable to build the booking summary." }, 500);
  }
}
