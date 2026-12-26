import { z } from "zod";
import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import {
  bearerToken,
  errorCode,
  errorMessage,
  getUserId,
  isPlatformAdmin,
  readJsonObject,
  validationDetails,
} from "../_shared/access.ts";

const decisionSchema = z.object({ decision: z.enum(["confirm", "reject"]) });
const STATUSES = ["pending_payment", "payment_submitted", "active", "rejected", "expired", "cancelled"];

const COLUMNS =
  "id,vehicle_id,operator_id,plan_id,plan_name,months,discount_percent,amount,status,upi_transaction_id," +
  "payment_submitted_at,reviewed_at,starts_at,ends_at,created_at," +
  "vehicle:vehicles(plate_no),operator:operators(owner_id)";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

/** Platform administrators review the UPI payments operators submit for subscriptions. */
export async function handleAdminVehicleSubscriptions(request: Request, db: any): Promise<Response> {
  if (request.method === "OPTIONS") return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET" && request.method !== "PATCH")
    return json({ error: "Use GET or PATCH." }, 405);
  const token = bearerToken(request);
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  const url = new URL(request.url);
  const subscriptionId = url.searchParams.get("subscription_id");
  const status = url.searchParams.get("status");
  if (request.method === "GET" && status && !STATUSES.includes(status))
    return json({ error: "Provide a valid status." }, 400);
  let decision: "confirm" | "reject" | null = null;
  if (request.method === "PATCH") {
    if (!isUuid(subscriptionId)) return json({ error: "Provide a valid subscription_id." }, 400);
    const body = await readJsonObject(request);
    if (!body) return json({ error: "Request body must be a JSON object." }, 400);
    const parsed = decisionSchema.safeParse(body);
    if (!parsed.success)
      return json({ error: "Invalid decision.", details: validationDetails(parsed.error.issues) }, 400);
    decision = parsed.data.decision;
  }

  try {
    const userId = await getUserId(db, token);
    if (!userId) return json({ error: "A valid bearer token is required." }, 401);
    if (!(await isPlatformAdmin(db, userId)))
      return json({ error: "Only platform administrators can manage subscriptions." }, 403);

    if (request.method === "GET") {
      let query = db.from("vehicle_subscriptions").select(COLUMNS).order("created_at", { ascending: false }).limit(500);
      if (status) query = query.eq("status", status);
      const { data, error } = await query;
      if (error) throw error;
      const names = new Map<string, string | null>();
      const subscriptions = await Promise.all(
        (data ?? []).map(async (row: any) => {
          const ownerId: string | null = row.operator?.owner_id ?? null;
          if (ownerId && !names.has(ownerId)) {
            const { data: name } = await db.rpc("user_display_name", { p_user_id: ownerId });
            names.set(ownerId, typeof name === "string" ? name : null);
          }
          const { vehicle, operator: _operator, ...rest } = row;
          return {
            ...rest,
            amount: Number(rest.amount),
            discount_percent: Number(rest.discount_percent),
            plate_no: vehicle?.plate_no ?? null,
            operator_name: ownerId ? names.get(ownerId) ?? null : null,
          };
        }),
      );
      return json({ subscriptions });
    }

    if (decision === "confirm") {
      const { data, error } = await db.rpc("activate_vehicle_subscription", {
        p_id: subscriptionId,
        p_reviewer: userId,
      });
      if (error) throw error;
      return json({ subscription: data });
    }
    const { data, error } = await db
      .from("vehicle_subscriptions")
      .update({ status: "rejected", reviewed_by: userId, reviewed_at: new Date().toISOString() })
      .eq("id", subscriptionId)
      .eq("status", "payment_submitted")
      .select("id,status")
      .maybeSingle();
    if (error) throw error;
    return data
      ? json({ subscription: data })
      : json({ error: "This subscription is not awaiting payment review." }, 409);
  } catch (error) {
    const message = errorMessage(error);
    if (/not found/i.test(message)) return json({ error: "Subscription not found." }, 404);
    if (/not awaiting/i.test(message)) return json({ error: "This subscription is not awaiting payment review." }, 409);
    console.error("admin-vehicle-subscriptions failed:", errorCode(error), error);
    return json({ error: "Unable to manage subscriptions." }, 500);
  }
}
