import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type {
  BookingFilters,
  OperatorVehicleBookingStore,
  PaymentDecision,
} from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

export async function handleOperatorVehicleBookings(
  request: Request,
  store: OperatorVehicleBookingStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET" && request.method !== "PATCH")
    return json({ error: "Use GET or PATCH." }, 405);
  const url = new URL(request.url);
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  const vehicleId = url.searchParams.get("vehicle_id");
  const bookingId = url.searchParams.get("booking_id");
  const reviewBody = request.method === "PATCH" ? await readBody(request) : null;
  const decision = reviewBody?.payment_decision;
  const reason = reviewBody?.rejection_reason ?? null;
  if (!isUuid(vehicleId))
    return json({ error: "Provide a valid vehicle_id." }, 400);
  if (bookingId !== null && !isUuid(bookingId))
    return json({ error: "Provide a valid booking_id." }, 400);
  if (request.method === "PATCH" && !isUuid(bookingId))
    return json({ error: "Provide a valid booking_id." }, 400);
  if (request.method === "PATCH" && !reviewBody)
    return json({ error: "Request body must be valid JSON." }, 400);
  if (request.method === "PATCH" && decision !== "confirm" && decision !== "reject")
    return json(
      { error: "payment_decision must be confirm or reject." },
      400,
    );
  if (reason !== null && (typeof reason !== "string" || reason.trim().length > 500))
    return json({ error: "rejection_reason must be text of at most 500 characters." }, 400);
  const pagination = request.method === "GET" && !bookingId ? parsePagination(url) : null;
  if (request.method === "GET" && !bookingId && !pagination)
    return json(
      {
        error: "limit must be 1–100 and offset must be a non-negative integer.",
      },
      400,
    );
  const filters = pagination ? parseFilters(url) : null;
  if (pagination && !filters)
    return json(
      {
        error:
          "state must be review, confirmed or cancelled; from and to must be YYYY-MM-DD dates with from on or before to.",
      },
      400,
    );

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    const operatorId = await store.getVehicleOperatorId(vehicleId);
    if (!operatorId) return json({ error: "Vehicle not found." }, 404);
    if (request.method === "PATCH") {
      if (!(await store.authorizePaymentReview(userId, operatorId)))
        return json(
          { error: "You are not authorized to review booking payments." },
          403,
        );
      try {
        const paymentStatus = await store.reviewPayment(
          vehicleId,
          operatorId,
          bookingId!,
          userId,
          decision as PaymentDecision,
          decision === "reject" ? reason?.trim() || null : null,
        );
        if (!paymentStatus)
          return json(
            { error: "Booking payment is no longer awaiting review." },
            409,
          );
        return json({ booking: { id: bookingId, payment_status: paymentStatus } });
      } catch (error) {
        if (
          typeof error === "object" &&
          error !== null &&
          "code" in error &&
          String(error.code) === "P0001"
        )
          return json(
            { error: "Booking payment is no longer awaiting review." },
            409,
          );
        throw error;
      }
    }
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
      filters!,
    );
    return json({ ...page, pagination });
  } catch (error) {
    console.error("operator-vehicle-bookings failed:", error);
    return json({ error: "Unable to load vehicle bookings." }, 500);
  }
}

async function readBody(
  request: Request,
): Promise<Record<string, unknown> | null> {
  try {
    const body: unknown = await request.json();
    return body && typeof body === "object" && !Array.isArray(body)
      ? (body as Record<string, unknown>)
      : null;
  } catch {
    return null;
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

const BOOKING_STATES = ["review", "confirmed", "cancelled"];

function isIsoDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const date = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

/** Optional list filters. Returns null when one of them is malformed. */
function parseFilters(url: URL): BookingFilters | null {
  const state = url.searchParams.get("state");
  const from = url.searchParams.get("from");
  const to = url.searchParams.get("to");
  if (state !== null && !BOOKING_STATES.includes(state)) return null;
  if (from !== null && !isIsoDate(from)) return null;
  if (to !== null && !isIsoDate(to)) return null;
  if (from !== null && to !== null && from > to) return null;
  return {
    ...(from !== null ? { from } : {}),
    ...(to !== null ? { to } : {}),
    ...(state !== null ? { state: state as BookingFilters["state"] } : {}),
  };
}
