import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import {
  bookingStatusSchema,
  validationDetails,
  vehicleFieldsSchema,
} from "./validation.ts";
import type { OperatorVehicleStore } from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function invalidVehicleFields(
  issues: Array<{ path: PropertyKey[]; message: string }>,
): Response {
  return json(
    { error: "Invalid vehicle details.", details: validationDetails(issues) },
    400,
  );
}

function databaseError(error: unknown): Response {
  const code =
    typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "";
  if (code === "23505")
    return json(
      {
        error:
          "A vehicle with this plate number already exists for the operator.",
      },
      409,
    );
  if (code === "23503")
    return json(
      {
        error:
          "The selected vehicle layout does not exist, or the vehicle is in use.",
      },
      409,
    );
  console.error("operator-vehicles failed:", error);
  return json({ error: "Unable to save operator vehicle details." }, 500);
}

export async function handleOperatorVehicles(
  request: Request,
  store: OperatorVehicleStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  const url = new URL(request.url);
  const auth = request.headers.get("authorization") ?? "";
  const token = auth.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  if (request.method === "GET" || request.method === "POST") {
    const body = request.method === "POST" ? await readBody(request) : null;
    if (request.method === "POST" && !body)
      return json({ error: "Request body must be valid JSON." }, 400);
    try {
      const userId = await store.getUserId(token);
      if (!userId)
        return json({ error: "A valid bearer token is required." }, 401);
      const operatorId = await store.getOperatorId(userId);
      if (!operatorId)
        return json(
          { error: "No active operator is linked to this account." },
          403,
        );
      if (!(await store.authorize(userId, operatorId)))
        return json(
          {
            error:
              "You are not authorized to manage vehicles for this operator.",
          },
          403,
        );
      if (request.method === "GET")
        return json({ vehicles: await store.list(operatorId) });
      const parsed = vehicleFieldsSchema.safeParse(body);
      if (!parsed.success) return invalidVehicleFields(parsed.error.issues);
      const vehicle = await store.create({
        operator_id: operatorId,
        ...parsed.data,
      });
      return json({ vehicle }, 201);
    } catch (error) {
      return databaseError(error);
    }
  }

  if (request.method === "PATCH" || request.method === "DELETE") {
    const vehicleId = url.searchParams.get("vehicle_id");
    if (!isUuid(vehicleId))
      return json({ error: "Provide a valid vehicle_id." }, 400);
    if (
      request.method === "PATCH" &&
      url.searchParams.get("resource") === "bookings"
    )
      return handleBookingStatus(request, url, token, store);
    const body = request.method === "PATCH" ? await readBody(request) : null;
    if (request.method === "PATCH" && !body)
      return json({ error: "Request body must be valid JSON." }, 400);
    const parsed =
      request.method === "PATCH" ? vehicleFieldsSchema.safeParse(body) : null;
    if (parsed && !parsed.success)
      return invalidVehicleFields(parsed.error.issues);
    const fields = parsed?.success ? parsed.data : null;
    try {
      const userId = await store.getUserId(token);
      if (!userId)
        return json({ error: "A valid bearer token is required." }, 401);
      const operatorId = await store.getVehicleOperatorId(vehicleId);
      if (!operatorId) return json({ error: "Vehicle not found." }, 404);
      if (!(await store.authorize(userId, operatorId)))
        return json(
          {
            error:
              "You are not authorized to manage vehicles for this operator.",
          },
          403,
        );
      if (request.method === "PATCH") {
        const vehicle = await store.update(vehicleId, fields!);
        return vehicle
          ? json({ vehicle })
          : json({ error: "Vehicle not found." }, 404);
      }
      return (await store.remove(vehicleId))
        ? json({ deleted: true })
        : json({ error: "Vehicle not found." }, 404);
    } catch (error) {
      return databaseError(error);
    }
  }
  return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);
}

// Turns bookings on (`active`) or off (`approved`). Staff own every other status change.
const NOT_BOOKABLE_YET: Record<string, string> = {
  draft: "Submit this vehicle for approval before it can take bookings.",
  pending: "This vehicle is waiting for approval by platform staff.",
  suspended: "This vehicle is suspended. Contact support to reinstate it.",
};

async function handleBookingStatus(
  request: Request,
  url: URL,
  token: string,
  store: OperatorVehicleStore,
): Promise<Response> {
  const vehicleId = url.searchParams.get("vehicle_id") ?? "";
  const body = await readBody(request);
  if (!body) return json({ error: "Request body must be valid JSON." }, 400);
  const parsed = bookingStatusSchema.safeParse(body);
  if (!parsed.success)
    return json(
      {
        error: "Provide accepting_bookings as true or false.",
        details: validationDetails(parsed.error.issues),
      },
      400,
    );
  try {
    const userId = await store.getUserId(token);
    if (!userId) return json({ error: "A valid bearer token is required." }, 401);
    const vehicle = await store.getVehicle(vehicleId);
    if (!vehicle) return json({ error: "Vehicle not found." }, 404);
    if (!(await store.authorize(userId, vehicle.operator_id)))
      return json(
        { error: "You are not authorized to manage vehicles for this operator." },
        403,
      );
    if (vehicle.status !== "approved" && vehicle.status !== "active")
      return json(
        { error: NOT_BOOKABLE_YET[vehicle.status] ?? "This vehicle cannot change its booking status." },
        409,
      );
    const from = vehicle.status;
    const to = parsed.data.accepting_bookings ? "active" : "approved";
    const updated = await store.setBookingStatus(vehicleId, from, to);
    if (!updated)
      return json(
        { error: "The vehicle status changed. Refresh the page and try again." },
        409,
      );
    return json({ vehicle: updated });
  } catch (error) {
    return databaseError(error);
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
