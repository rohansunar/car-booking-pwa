import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import {
  bearerToken,
  errorCode,
  getUserId,
  isPlatformAdmin,
  readJsonObject,
  validationDetails,
} from "../_shared/access.ts";
import { planCreateSchema, planPatchSchema } from "./validation.ts";

const PLAN_COLUMNS = "id,name,months,base_price,discount_percent,price,is_active,created_at,updated_at";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

// Postgres returns numeric columns as strings through some paths; the API always sends numbers.
function present(row: any) {
  return {
    ...row,
    base_price: Number(row.base_price),
    discount_percent: Number(row.discount_percent),
    price: Number(row.price),
  };
}

function databaseError(error: unknown): Response {
  const code = errorCode(error);
  if (code === "23505") return json({ error: "A plan for that number of months already exists." }, 409);
  if (code === "23503")
    return json({ error: "This plan has subscriptions. Deactivate it instead of deleting it." }, 409);
  console.error("admin-subscription-plans failed:", error);
  return json({ error: "Unable to manage subscription plans." }, 500);
}

/** Platform administrators manage the plans operators choose from. */
export async function handleAdminSubscriptionPlans(request: Request, db: any): Promise<Response> {
  if (request.method === "OPTIONS") return new Response(null, { headers: corsHeaders });
  if (!["GET", "POST", "PATCH", "DELETE"].includes(request.method))
    return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);
  const token = bearerToken(request);
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  const planId = new URL(request.url).searchParams.get("plan_id");
  if ((request.method === "PATCH" || request.method === "DELETE") && !isUuid(planId))
    return json({ error: "Provide a valid plan_id." }, 400);

  let fields: Record<string, unknown> | null = null;
  if (request.method === "POST" || request.method === "PATCH") {
    fields = await readJsonObject(request);
    if (!fields) return json({ error: "Request body must be a JSON object." }, 400);
  }
  const parsed =
    request.method === "POST"
      ? planCreateSchema.safeParse(fields)
      : request.method === "PATCH"
      ? planPatchSchema.safeParse(fields)
      : null;
  if (parsed && !parsed.success)
    return json({ error: "Invalid subscription plan.", details: validationDetails(parsed.error.issues) }, 400);

  try {
    const userId = await getUserId(db, token);
    if (!userId) return json({ error: "A valid bearer token is required." }, 401);
    if (!(await isPlatformAdmin(db, userId)))
      return json({ error: "Only platform administrators can manage subscription plans." }, 403);

    if (request.method === "GET") {
      const { data, error } = await db.from("subscription_plans").select(PLAN_COLUMNS).order("months");
      if (error) throw error;
      return json({ plans: (data ?? []).map(present) });
    }
    if (request.method === "POST") {
      const { data, error } = await db.from("subscription_plans").insert(parsed!.data).select(PLAN_COLUMNS).single();
      if (error) throw error;
      return json({ plan: present(data) }, 201);
    }
    if (request.method === "PATCH") {
      const { data, error } = await db
        .from("subscription_plans")
        .update({ ...parsed!.data, updated_at: new Date().toISOString() })
        .eq("id", planId)
        .select(PLAN_COLUMNS)
        .maybeSingle();
      if (error) throw error;
      return data ? json({ plan: present(data) }) : json({ error: "Plan not found." }, 404);
    }
    const { data, error } = await db.from("subscription_plans").delete().eq("id", planId).select("id").maybeSingle();
    if (error) throw error;
    return data ? json({ deleted: true }) : json({ error: "Plan not found." }, 404);
  } catch (error) {
    return databaseError(error);
  }
}
