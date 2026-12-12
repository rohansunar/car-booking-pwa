import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type { OperatorVehicleBookingStore } from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

export async function handleOperatorVehicleBookings(
  request: Request,
  store: OperatorVehicleBookingStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET") return json({ error: "Use GET." }, 405);
  const url = new URL(request.url);
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  const vehicleId = url.searchParams.get("vehicle_id");
  const bookingId = url.searchParams.get("booking_id");
  if (!isUuid(vehicleId))
    return json({ error: "Provide a valid vehicle_id." }, 400);
  if (bookingId !== null && !isUuid(bookingId))
    return json({ error: "Provide a valid booking_id." }, 400);
  const pagination = bookingId ? null : parsePagination(url);
  if (!bookingId && !pagination)
    return json(
      {
        error: "limit must be 1–100 and offset must be a non-negative integer.",
      },
      400,
    );

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    const operatorId = await store.getVehicleOperatorId(vehicleId);
    if (!operatorId) return json({ error: "Vehicle not found." }, 404);
    if (!(await store.authorize(userId, operatorId)))
      return json(
        { error: "You are not authorized to view bookings for this operator." },
        403,
      );

    if (bookingId) {
      const booking = await store.get(vehicleId, operatorId, bookingId);
      return booking
        ? json({ booking })
        : json({ error: "Booking not found for this vehicle." }, 404);
    }
    const page = await store.list(
      vehicleId,
      operatorId,
      pagination!.limit,
      pagination!.offset,
    );
    return json({ ...page, pagination });
  } catch (error) {
    console.error("operator-vehicle-bookings failed:", error);
    return json({ error: "Unable to load vehicle bookings." }, 500);
  }
}

function parsePagination(url: URL): { limit: number; offset: number } | null {
  const limitValue = url.searchParams.get("limit");
  const offsetValue = url.searchParams.get("offset");
  const limit = limitValue === null ? 50 : Number(limitValue);
  const offset = offsetValue === null ? 0 : Number(offsetValue);
  if (
    !Number.isSafeInteger(limit) ||
    limit < 1 ||
    limit > 100 ||
    !Number.isSafeInteger(offset) ||
    offset < 0
  )
    return null;
  return { limit, offset };
}
