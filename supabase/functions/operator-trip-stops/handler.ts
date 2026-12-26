import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type { OperatorTripStopStore, TripStopFields } from "./types.ts";
import {
  stopPointsSchema,
  tripStopFieldsSchema,
  tripStopScheduleIssues,
  validationDetails,
} from "./validation.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function databaseError(error: unknown, method: string): Response {
  const code =
    typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "";
  if (code === "23503" && method === "DELETE")
    return json(
      {
        error:
          "This stop cannot be deleted while it is referenced by bookings.",
      },
      409,
    );
  const message =
    typeof error === "object" && error !== null && "message" in error
      ? String(error.message)
      : "";
  if (code === "23505" && message.includes("duplicate trip")) {
    return json(
      {
        error:
          "This vehicle already has a trip departing at this time on one of these days.",
      },
      409,
    );
  }
  if (code === "23503" && message.includes("used by bookings"))
    return json(
      { error: "This stop's location cannot change because bookings use it." },
      409,
    );
  if (code === "23514" && message.includes("point is not available"))
    return json(
      { error: "A selected point is not available for this stop's location." },
      400,
    );
  if (code === "23505")
    return json(
      { error: "A stop with this order already exists. Retry the request." },
      409,
    );
  if (code === "23514")
    return json(
      {
        error:
          "Stop times are not valid. A departure cannot be before its arrival, and a stop needs at least one time.",
      },
      400,
    );
  if (code === "23503" || code === "22007")
    return json(
      { error: "Stop details reference an invalid location or schedule." },
      400,
    );
  console.error("operator-trip-stops failed:", error);
  return json({ error: "Unable to save trip stop details." }, 500);
}

export async function handleOperatorTripStops(
  request: Request,
  store: OperatorTripStopStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  const url = new URL(request.url);
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);
  if (!["GET", "POST", "PUT", "PATCH", "DELETE"].includes(request.method))
    return json({ error: "Use GET, POST, PUT, PATCH, or DELETE." }, 405);

  const isWrite = ["POST", "PATCH"].includes(request.method);
  // PUT replaces the pickup/drop-off points selected for one stop.
  const isPoints = request.method === "PUT";
  const body = isWrite || isPoints ? await readBody(request) : null;
  if ((isWrite || isPoints) && !body)
    return json({ error: "Request body must be valid JSON." }, 400);
  const vehicleId =
    request.method === "POST"
      ? body?.vehicle_id
      : url.searchParams.get("vehicle_id");
  const tripId =
    request.method === "POST" ? body?.trip_id : url.searchParams.get("trip_id");
  const needsStop = ["PUT", "PATCH", "DELETE"].includes(request.method);
  const stopId = needsStop ? url.searchParams.get("stop_id") : null;
  if (!isUuid(vehicleId))
    return json({ error: "Provide a valid vehicle_id." }, 400);
  if (!isUuid(tripId)) return json({ error: "Provide a valid trip_id." }, 400);
  if (needsStop && !isUuid(stopId))
    return json({ error: "Provide a valid stop_id." }, 400);

  let pointIds: string[] = [];
  if (isPoints) {
    const parsed = stopPointsSchema.safeParse(body);
    if (!parsed.success)
      return json(
        {
          error: "Invalid stop points.",
          details: validationDetails(parsed.error.issues),
        },
        400,
      );
    pointIds = parsed.data.point_ids;
  }

  let fields: TripStopFields | null = null;
  if (isWrite) {
    const parsed = tripStopFieldsSchema.safeParse(body);
    if (!parsed.success)
      return json(
        {
          error: "Invalid trip stop details.",
          details: validationDetails(parsed.error.issues),
        },
        400,
      );
    fields = parsed.data;
  }

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    const trip = await store.getTrip(tripId, vehicleId);
    if (!trip) return json({ error: "Trip not found for this vehicle." }, 404);
    if (!(await store.authorize(userId, trip.operator_id)))
      return json(
        {
          error:
            "You are not authorized to manage trip stops for this operator.",
        },
        403,
      );
    if (
      request.method === "POST" &&
      fields &&
      (await store.locationAlreadyOnTrip(tripId, fields.location_id))
    ) {
      return json(
        { error: "This location is already a stop on this trip." },
        409,
      );
    }

    if (fields) {
      const issues = tripStopScheduleIssues(
        fields,
        trip.operating_days !== null,
      );
      if (issues.length)
        return json(
          {
            error: "Stop times do not match the trip schedule.",
            details: issues,
          },
          400,
        );
    }
    if (request.method === "GET")
      return json({ stops: await store.list(tripId) });
    if (isPoints)
      return (await store.setPoints(tripId, stopId!, pointIds))
        ? json({ saved: true })
        : json({ error: "Trip stop not found." }, 404);
    if (request.method === "POST")
      return json({ stop: await store.create(tripId, fields!) }, 201);
    if (request.method === "PATCH") {
      const stop = await store.update(tripId, stopId!, fields!);
      return stop
        ? json({ stop })
        : json({ error: "Trip stop not found." }, 404);
    }
    const result = await store.remove(tripId, stopId!);
    if (result === "not_last")
      return json(
        {
          error:
            "Only the final stop can be deleted. Remove stops in reverse order.",
        },
        409,
      );
    return result === "deleted"
      ? json({ deleted: true })
      : json({ error: "Trip stop not found." }, 404);
  } catch (error) {
    return databaseError(error, request.method);
  }
}

async function readBody(
  request: Request,
): Promise<Record<string, unknown> | null> {
  try {
    const value = await request.json();
    return value && typeof value === "object" && !Array.isArray(value)
      ? (value as Record<string, unknown>)
      : null;
  } catch {
    return null;
  }
}
