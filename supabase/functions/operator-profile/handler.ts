import { corsHeaders } from "../_shared/cors.ts";
import { operatorProfileSchema, validationDetails } from "./validation.ts";
import type { OperatorProfileInput, OperatorProfileStore } from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function databaseError(error: unknown): Response {
  console.error("operator-profile failed:", error);
  return json({ error: "Unable to save operator details." }, 500);
}

export async function handleOperatorProfile(
  request: Request,
  store: OperatorProfileStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET" && request.method !== "POST") {
    return json({ error: "Use GET or POST." }, 405);
  }

  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  let body: Record<string, unknown> | null = null;
  if (request.method === "POST") {
    try {
      const value = await request.json();
      if (value && typeof value === "object" && !Array.isArray(value))
        body = value as Record<string, unknown>;
    } catch {
      /* handled below */
    }
    if (!body) return json({ error: "Request body must be valid JSON." }, 400);
  }

  let profileInput: OperatorProfileInput | null = null;
  if (request.method === "POST") {
    const parsed = operatorProfileSchema.safeParse(body);
    if (!parsed.success) {
      return json(
        {
          error: "Invalid operator details.",
          details: validationDetails(parsed.error.issues),
        },
        400,
      );
    }
    profileInput = parsed.data;
  }

  try {
    const account = await store.getAccount(token);
    if (!account)
      return json({ error: "A valid bearer token is required." }, 401);
    const operatorId = await store.getOperatorId(account.id);
    if (!operatorId)
      return json(
        { error: "No active operator is linked to this account." },
        403,
      );
    if (request.method === "POST" && !(await store.authorize(account.id, operatorId))) {
      return json(
        { error: "You are not authorized to manage this operator." },
        403,
      );
    }
    if (request.method === "GET") {
      const profile = await store.getProfile(account, operatorId);
      return profile
        ? json({ operator: profile })
        : json({ error: "Operator not found." }, 404);
    }
    const operator = await store.saveProfile(account, operatorId, profileInput!);
    return operator
      ? json({ operator })
      : json({ error: "Operator not found." }, 404);
  } catch (error) {
    return databaseError(error);
  }
}
