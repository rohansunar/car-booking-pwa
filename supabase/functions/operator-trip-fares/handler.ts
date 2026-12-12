import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import { buildFareGrid, hasEveryStop } from "./fare-grid.ts";
import type {
  OperatorTripFareStore,
  TripFareFields,
  TripFareResponse,
} from "./types.ts";
import {
  createFareSchema,
  updateFareSchema,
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
  if (code === "23505")
    return json(
      { error: "A fare already exists for this seat and stop pair." },
      409,
    );
  if (code === "23503" || code === "23514")
    return json(
      { error: "Fare details reference an invalid stop or price." },
      400,
    );
  console.error("operator-trip-fares failed:", error);
  return json(
    {
      error:
        method === "DELETE"
          ? "Unable to delete trip fare."
          : "Unable to save trip fare.",
    },
    500,
  );
}

export async function handleOperatorTripFares(
  request: Request,
  store: OperatorTripFareStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  const url = new URL(request.url);
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);
  if (!["GET", "POST", "PATCH", "DELETE"].includes(request.method))
    return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);

  const isWrite = ["POST", "PATCH"].includes(request.method);
  const body = isWrite ? await readBody(request) : null;
  if (isWrite && !body)
    return json({ error: "Request body must be valid JSON." }, 400);
  const vehicleId =
    request.method === "POST"
      ? body?.vehicle_id
      : url.searchParams.get("vehicle_id");
  const tripId =
    request.method === "POST" ? body?.trip_id : url.searchParams.get("trip_id");
  if (!isUuid(vehicleId))
    return json({ error: "Provide a valid vehicle_id." }, 400);
  if (!isUuid(tripId)) return json({ error: "Provide a valid trip_id." }, 400);

  const fareKey =
    request.method === "PATCH" || request.method === "DELETE"
      ? parseFareKey(url)
      : null;
  if ((request.method === "PATCH" || request.method === "DELETE") && !fareKey) {
    return json(
      {
        error:
          "Provide valid from_stop_order, to_stop_order, and seat_code query parameters.",
      },
      400,
    );
  }
  if (fareKey && fareKey.to_stop_order <= fareKey.from_stop_order) {
    return json(
      { error: "to_stop_order must be greater than from_stop_order." },
      400,
    );
  }

  let fare: TripFareFields | null = null;
  let updatedPrice: number | null = null;
  if (request.method === "POST") {
    const parsed = createFareSchema.safeParse(body);
    if (!parsed.success)
      return json(
        {
          error: "Invalid trip fare details.",
          details: validationDetails(parsed.error.issues),
        },
        400,
      );
    fare = parsed.data;
  } else if (request.method === "PATCH") {
    const parsed = updateFareSchema.safeParse(body);
    if (!parsed.success)
      return json(
        {
          error: "Invalid trip fare details.",
          details: validationDetails(parsed.error.issues),
        },
        400,
      );
    updatedPrice = parsed.data.price;
  }

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    const trip = await store.getTripContext(tripId, vehicleId);
    if (!trip) return json({ error: "Trip not found for this vehicle." }, 404);
    if (!(await store.authorize(userId, trip.operator_id)))
      return json(
        { error: "You are not authorized to manage fares for this operator." },
        403,
      );

    if (request.method === "POST" && fare) {
      if (
        !trip.stop_orders.includes(fare.from_stop_order) ||
        !trip.stop_orders.includes(fare.to_stop_order)
      ) {
        return json(
          {
            error:
              "from_stop_order and to_stop_order must identify stops on this trip.",
          },
          400,
        );
      }
      if (
        !hasEveryStop(
          trip.stop_orders,
          fare.from_stop_order,
          fare.to_stop_order,
        )
      ) {
        return json(
          { error: "This stop pair is missing one or more trip stops." },
          400,
        );
      }
      if (!trip.seat_codes.includes(fare.seat_code))
        return json(
          {
            error:
              "seat_code is not a passenger seat in this vehicle's layout.",
          },
          400,
        );
    }

    if (request.method === "GET") {
      const response: TripFareResponse = {
        layout: trip.layout,
        fares: buildFareGrid(trip, await store.list(tripId)),
      };
      return json(response);
    }
    if (request.method === "POST")
      return json({ fare: await store.create(tripId, fare!) }, 201);
    if (request.method === "PATCH") {
      const updated = await store.update(tripId, fareKey!, updatedPrice!);
      return updated
        ? json({ fare: updated })
        : json({ error: "Trip fare not found." }, 404);
    }
    return (await store.remove(tripId, fareKey!))
      ? json({ deleted: true })
      : json({ error: "Trip fare not found." }, 404);
  } catch (error) {
    return databaseError(error, request.method);
  }
}

function parseFareKey(url: URL): Omit<TripFareFields, "price"> | null {
  const from = Number(url.searchParams.get("from_stop_order"));
  const to = Number(url.searchParams.get("to_stop_order"));
  const seat = url.searchParams.get("seat_code")?.trim().toUpperCase() ?? "";
  if (
    !Number.isInteger(from) ||
    from < 1 ||
    !Number.isInteger(to) ||
    to < 1 ||
    !seat ||
    seat.length > 10
  )
    return null;
  return { from_stop_order: from, to_stop_order: to, seat_code: seat };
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
