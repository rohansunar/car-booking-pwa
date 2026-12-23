import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import {
  tripFieldsSchema,
  tripPatchSchema,
  validationDetails,
} from "./validation.ts";
import type {
  CreateTripInput,
  OperatorTripStore,
  TripFields,
} from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function databaseError(error: unknown, method: string): Response {
  const code =
    typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "";
  if (code === "23505")
    return json(
      {
        error:
          "This vehicle already has a trip on one of these days with the same departure, or one still waiting for stops.",
      },
      409,
    );
  if (code === "23503" && method === "DELETE")
    return json(
      {
        error:
          "This trip cannot be deleted while it is referenced by bookings.",
      },
      409,
    );
  if (code === "23503" || code === "23514" || code === "22007")
    return json(
      { error: "Trip details do not match a valid vehicle or schedule." },
      400,
    );
  console.error("operator-trips failed:", error);
  return json({ error: "Unable to save trip details." }, 500);
}

export async function handleOperatorTrips(
  request: Request,
  store: OperatorTripStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  const url = new URL(request.url);
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);
  const isWrite = ["POST", "PATCH", "DELETE"].includes(request.method);
  if (!isWrite && request.method !== "GET")
    return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);
  const body =
    isWrite && request.method !== "DELETE" ? await readBody(request) : null;
  if (isWrite && request.method !== "DELETE" && !body)
    return json({ error: "Request body must be valid JSON." }, 400);

  const vehicleId =
    request.method === "GET"
      ? url.searchParams.get("vehicle_id")
      : body?.vehicle_id;
  const tripId =
    request.method === "PATCH" || request.method === "DELETE"
      ? url.searchParams.get("trip_id")
      : null;
  if (
    (request.method === "GET" || request.method === "POST") &&
    !isUuid(vehicleId)
  )
    return json({ error: "Provide a valid vehicle_id." }, 400);
  if (
    (request.method === "PATCH" || request.method === "DELETE") &&
    !isUuid(tripId)
  )
    return json({ error: "Provide a valid trip_id." }, 400);
  let tripFields: TripFields | null = null;
  let tripPatch: Partial<TripFields> | null = null;
  if (request.method === "POST" || request.method === "PATCH") {
    const parsed =
      request.method === "PATCH"
        ? tripPatchSchema.safeParse(body)
        : tripFieldsSchema.safeParse(body);
    if (!parsed.success)
      return json(
        {
          error: "Invalid trip details.",
          details: validationDetails(parsed.error.issues),
        },
        400,
      );
    if (request.method === "PATCH") tripPatch = parsed.data;
    else tripFields = parsed.data;
  }

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    const operatorId =
      request.method === "PATCH" || request.method === "DELETE"
        ? await store.getTripOperatorId(tripId!)
        : await store.getVehicleOperatorId(vehicleId as string);
    if (!operatorId)
      return json(
        {
          error:
            request.method === "PATCH" || request.method === "DELETE"
              ? "Trip not found."
              : "Vehicle not found.",
        },
        404,
      );
    if (!(await store.authorize(userId, operatorId)))
      return json(
        { error: "You are not authorized to manage trips for this operator." },
        403,
      );
    if (request.method === "GET")
      return json({ trips: await store.list(vehicleId as string) });
    if (request.method === "POST")
      return json(
        {
          trip: await store.create({
            ...tripFields!,
            vehicle_id: vehicleId as string,
            operator_id: operatorId,
          }),
        },
        201,
      );
    if (request.method === "PATCH") {
      // The schedule type is fixed at creation; only the days of a repeating trip can change.
      if (tripPatch && "operating_days" in tripPatch) {
        const current = await store.getTripScheduleType(tripId!);
        if (!current) return json({ error: "Trip not found." }, 404);
        const requested = tripPatch.operating_days === null ? "once" : "recurring";
        if (current !== requested)
          return json(
            {
              error:
                "The schedule type cannot be changed once a trip is created. Create a new trip instead.",
            },
            409,
          );
      }
      const trip = await store.update(tripId!, tripPatch!);
      return trip ? json({ trip }) : json({ error: "Trip not found." }, 404);
    }
    return (await store.remove(tripId!))
      ? json({ deleted: true })
      : json({ error: "Trip not found." }, 404);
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
