import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type { LocationStore } from "./types.ts";
import {
  locationCreateSchema,
  locationPatchSchema,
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
      { error: "A location with this name already exists." },
      409,
    );
  console.error("admin-locations failed:", error);
  return json({ error: "Unable to manage locations." }, 500);
}

export async function handleAdminLocations(
  request: Request,
  store: LocationStore,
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

  let locationId: string | null = null;
  let fields: Record<string, unknown> | null = null;
  if (request.method === "PATCH" || request.method === "DELETE") {
    locationId = new URL(request.url).searchParams.get("location_id");
    if (!isUuid(locationId))
      return json({ error: "Provide a valid location_id." }, 400);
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
      ? locationCreateSchema.safeParse(fields)
      : request.method === "PATCH"
      ? locationPatchSchema.safeParse(fields)
      : null;
  if (parsed && !parsed.success) {
    return json(
      {
        error: "Invalid location details.",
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
        { error: "Only platform administrators can manage locations." },
        403,
      );

    if (request.method === "GET") {
      return json({ locations: await store.list() });
    }
    if (request.method === "POST") {
      const location = await store.create(parsed!.data);
      return location
        ? json({ location }, 201)
        : json({ error: "Location could not be created." }, 500);
    }
    if (request.method === "PATCH") {
      const location = await store.update(locationId!, parsed!.data);
      return location
        ? json({ location })
        : json({ error: "Location not found." }, 404);
    }
    // DELETE
    const deleted = await store.delete(locationId!);
    return deleted
      ? json({ deleted: true })
      : json({ error: "Location not found." }, 404);
  } catch (error) {
    if (request.method === "GET") {
      console.error("admin-locations read failed:", error);
      return json({ error: "Unable to load locations." }, 500);
    }
    return databaseError(error);
  }
}
