import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type { OperatorStore } from "./types.ts";
import {
  operatorCreateSchema,
  operatorPatchSchema,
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
      { error: "An operator with these details already exists." },
      409,
    );
  console.error("admin-operators failed:", error);
  return json({ error: "Unable to manage operators." }, 500);
}

export async function handleAdminOperators(
  request: Request,
  store: OperatorStore,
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

  let operatorId: string | null = null;
  let fields: Record<string, unknown> | null = null;
  if (request.method === "PATCH" || request.method === "DELETE") {
    operatorId = new URL(request.url).searchParams.get("operator_id");
    if (!isUuid(operatorId))
      return json({ error: "Provide a valid operator_id." }, 400);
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
      ? operatorCreateSchema.safeParse(fields)
      : request.method === "PATCH"
      ? operatorPatchSchema.safeParse(fields)
      : null;
  if (parsed && !parsed.success) {
    return json(
      {
        error: "Invalid operator details.",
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
        { error: "Only platform administrators can manage operators." },
        403,
      );

    if (request.method === "GET") {
      return json({ operators: await store.list() });
    }
    if (request.method === "POST") {
      const ownerId = parsed!.data.owner_id;
      const operator = await store.create(ownerId, {
        upi_id: parsed!.data.upi_id,
        status: parsed!.data.status,
      });
      return operator
        ? json({ operator }, 201)
        : json({ error: "Operator could not be created." }, 500);
    }
    if (request.method === "PATCH") {
      const operator = await store.update(operatorId!, {
        upi_id: parsed!.data.upi_id,
        status: parsed!.data.status,
      });
      return operator
        ? json({ operator })
        : json({ error: "Operator not found." }, 404);
    }
    // DELETE
    const deleted = await store.delete(operatorId!);
    return deleted
      ? json({ deleted: true })
      : json({ error: "Operator not found." }, 404);
  } catch (error) {
    if (request.method === "GET") {
      console.error("admin-operators read failed:", error);
      return json({ error: "Unable to load operators." }, 500);
    }
    return databaseError(error);
  }
}
