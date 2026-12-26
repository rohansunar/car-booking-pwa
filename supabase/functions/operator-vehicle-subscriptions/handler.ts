import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import { bearerToken, readJsonObject, validationDetails } from "../_shared/access.ts";
import { paymentSubmissionSchema, subscribeSchema } from "./validation.ts";
import { SubscriptionError, type OperatorSubscriptionStore } from "./types.ts";

// Payment responses carry the payee's UPI ID and an amount, so they must never be cached.
const headers = { ...corsHeaders, "Cache-Control": "no-store" };

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers });
}

/**
 * Operator subscriptions for vehicles.
 *   GET                                     the operator's subscriptions (?vehicle_id= to filter)
 *   GET ?resource=plans                     plans the operator can choose from
 *   GET ?resource=payment&subscription_id=  UPI request and QR code for an unpaid subscription
 *   POST   { vehicle_id, plan_id }          choose a plan for a vehicle
 *   PATCH  ?subscription_id= { upi_transaction_id }  submit the UTR after paying
 */
export async function handleOperatorVehicleSubscriptions(
  request: Request,
  store: OperatorSubscriptionStore,
): Promise<Response> {
  if (request.method === "OPTIONS") return new Response(null, { headers });
  if (!["GET", "POST", "PATCH"].includes(request.method)) return json({ error: "Use GET, POST, or PATCH." }, 405);
  const token = bearerToken(request);
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  const params = new URL(request.url).searchParams;
  const resource = params.get("resource");
  const subscriptionId = params.get("subscription_id");
  const vehicleId = params.get("vehicle_id");
  if (resource && resource !== "plans" && resource !== "payment")
    return json({ error: "Resource must be plans or payment when provided." }, 400);
  if (vehicleId && !isUuid(vehicleId)) return json({ error: "Provide a valid vehicle_id." }, 400);
  const needsId = request.method === "PATCH" || resource === "payment";
  if (needsId && !isUuid(subscriptionId)) return json({ error: "Provide a valid subscription_id." }, 400);

  let body: Record<string, unknown> | null = null;
  if (request.method !== "GET") {
    body = await readJsonObject(request);
    if (!body) return json({ error: "Request body must be valid JSON." }, 400);
  }
  const schema = request.method === "POST" ? subscribeSchema : paymentSubmissionSchema;
  const parsed = request.method === "GET" ? null : schema.safeParse(body);
  if (parsed && !parsed.success)
    return json({ error: "Invalid subscription details.", details: validationDetails(parsed.error.issues) }, 400);

  try {
    const userId = await store.getUserId(token);
    if (!userId) return json({ error: "A valid bearer token is required." }, 401);
    const operatorId = await store.authorize(userId);

    if (request.method === "GET") {
      if (resource === "plans") return json({ plans: await store.listPlans() });
      if (resource === "payment") return json(await store.payment(operatorId, subscriptionId!));
      return json({ subscriptions: await store.list(operatorId, vehicleId) });
    }
    if (request.method === "POST") {
      const { vehicle_id, plan_id } = parsed!.data as { vehicle_id: string; plan_id: string };
      return json({ subscription: await store.subscribe(operatorId, userId, vehicle_id, plan_id) }, 201);
    }
    const { upi_transaction_id } = parsed!.data as { upi_transaction_id: string };
    return json({ subscription: await store.submitPayment(operatorId, subscriptionId!, upi_transaction_id) });
  } catch (error) {
    if (error instanceof SubscriptionError) return json({ error: error.message }, error.status);
    console.error("operator-vehicle-subscriptions failed:", error);
    return json({ error: "Unable to manage vehicle subscriptions." }, 500);
  }
}
