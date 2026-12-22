import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type { LocationPointStore } from "./types.ts";
import {
  locationPointCreateSchema,
  locationPointPatchSchema,
  validationDetails,
} from "./validation.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function databaseError(error: unknown): Response {
  const code =
    typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "";
  if (code === "23505")
    return json(
      { error: "A location point with this name already exists for the location and type." },
      409,
    );
  if (code === "23503")
    return json(
      { error: "The referenced location does not exist, or the point is referenced by a booking." },
      409,
    );
  console.error("admin-location-points failed:", error);
  return json({ error: "Unable to manage location points." }, 500);
}

export async function handleAdminLocationPoints(
  request: Request,
  store: LocationPointStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (!["GET", "POST", "PATCH", "DELETE"].includes(request.method)) {
    return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);
  }
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  let locationPointId: string | null = null;
  let locationId: string | undefined;
  let fields: Record<string, unknown> | null = null;
  if (request.method === "PATCH" || request.method === "DELETE") {
    locationPointId = new URL(request.url).searchParams.get("location_point_id");
    if (!isUuid(locationPointId))
      return json({ error: "Provide a valid location_point_id." }, 400);
  }
  if (request.method === "GET") {
    const rawLocationId = new URL(request.url).searchParams.get("location_id");
    if (rawLocationId) {
      if (!isUuid(rawLocationId))
        return json({ error: "Provide a valid location_id." }, 400);
      locationId = rawLocationId;
    }
  }
  if (request.method === "POST" || request.method === "PATCH") {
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
    request.method === "POST"
      ? locationPointCreateSchema.safeParse(fields)
      : request.method === "PATCH"
      ? locationPointPatchSchema.safeParse(fields)
      : null;
  if (parsed && !parsed.success) {
    return json(
      {
        error: "Invalid location point details.",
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
        { error: "Only platform administrators can manage location points." },
        403,
      );

    if (request.method === "GET") {
      return json({ location_points: await store.list(locationId) });
    }
    if (request.method === "POST") {
      const point = await store.create(parsed!.data);
      return point
        ? json({ location_point: point }, 201)
        : json({ error: "Location point could not be created." }, 500);
    }
    if (request.method === "PATCH") {
      const point = await store.update(locationPointId!, parsed!.data);
      return point
        ? json({ location_point: point })
        : json({ error: "Location point not found." }, 404);
    }
    // DELETE
    const deleted = await store.delete(locationPointId!);
    return deleted
      ? json({ deleted: true })
      : json({ error: "Location point not found." }, 404);
  } catch (error) {
    if (request.method === "GET") {
      console.error("admin-location-points read failed:", error);
      return json({ error: "Unable to load location points." }, 500);
    }
    return databaseError(error);
  }
}
