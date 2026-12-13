import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type { AdminVehicleStore } from "./types.ts";
import { adminVehiclePatchSchema, validationDetails } from "./validation.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function databaseError(error: unknown): Response {
  const code =
    typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "";
  if (code === "INVALID_VEHICLE_LAYOUT" || code === "23503") {
    return json(
      {
        error:
          "The selected vehicle layout does not exist, or the vehicle is referenced by an incompatible record.",
      },
      409,
    );
  }
  if (code === "23505")
    return json(
      {
        error:
          "A vehicle with this plate number already exists for the operator.",
      },
      409,
    );
  console.error("admin-vehicles failed:", error);
  return json({ error: "Unable to save vehicle details." }, 500);
}

export async function handleAdminVehicles(
  request: Request,
  store: AdminVehicleStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET" && request.method !== "PATCH") {
    return json({ error: "Use GET or PATCH." }, 405);
  }
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  let vehicleId: string | null = null;
  let fields: Record<string, unknown> | null = null;
  if (request.method === "PATCH") {
    vehicleId = new URL(request.url).searchParams.get("vehicle_id");
    if (!isUuid(vehicleId))
      return json({ error: "Provide a valid vehicle_id." }, 400);
    try {
      const value = await request.json();
      if (value && typeof value === "object" && !Array.isArray(value))
        fields = value as Record<string, unknown>;
    } catch {
      /* invalid JSON is handled below */
    }
    if (!fields)
      return json({ error: "Request body must be a JSON object." }, 400);
  }

  const parsed =
    request.method === "PATCH"
      ? adminVehiclePatchSchema.safeParse(fields)
      : null;
  if (parsed && !parsed.success) {
    return json(
      {
        error: "Invalid vehicle details.",
        details: validationDetails(parsed.error.issues),
      },
      400,
    );
  }

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    if (!(await store.isPlatformAdmin(userId)))
      return json(
        { error: "Only platform administrators can manage vehicles." },
        403,
      );
    if (request.method === "GET") {
      const url = new URL(request.url);
      const resource = url.searchParams.get("resource");
      if (resource === "trips") {
        const tripVehicleId = url.searchParams.get("vehicle_id");
        if (!isUuid(tripVehicleId)) {
          return json({ error: "Provide a valid vehicle_id." }, 400);
        }
        return json({ trips: await store.listTrips(tripVehicleId) });
      }
      if (resource) {
        return json({ error: "Resource must be trips when provided." }, 400);
      }
      return json({ vehicles: await store.list() });
    }
    const vehicle = await store.update(vehicleId!, parsed!.data);
    return vehicle
      ? json({ vehicle })
      : json({ error: "Vehicle not found." }, 404);
  } catch (error) {
    if (request.method === "GET") {
      console.error("admin-vehicles read failed:", error);
      return json({ error: "Unable to load vehicle details." }, 500);
    }
    return databaseError(error);
  }
}
