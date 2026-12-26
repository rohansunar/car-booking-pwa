import QRCode from "qrcode";
import { buildUpiUri, formatUpiAmount, isValidVpa } from "../_shared/upi.ts";
import { errorCode, getOperatorId, getUserId, hasOperatorPermission } from "../_shared/access.ts";
import {
  SubscriptionError,
  type OperatorSubscriptionStore,
  type SubscriptionPayment,
  type SubscriptionPlan,
  type VehicleSubscription,
} from "./types.ts";

export const UPI_SETTING_KEY = "subscription_upi_id";
const PAYEE_NAME = "WAYO Intercity";

const PLAN_COLUMNS = "id,name,months,base_price,discount_percent,price";
const SUBSCRIPTION_COLUMNS =
  "id,vehicle_id,plan_id,plan_name,months,discount_percent,amount,status,payment_submitted_at,starts_at,ends_at,created_at";

function present<T extends Record<string, any>>(row: T): T {
  const out: Record<string, any> = { ...row };
  for (const key of ["base_price", "discount_percent", "price", "amount"])
    if (key in out) out[key] = Number(out[key]);
  return out as T;
}

// The activation function returns the whole row; the operator only sees these fields.
function toSubscription(row: Record<string, any>): VehicleSubscription {
  const out: Record<string, any> = {};
  for (const key of SUBSCRIPTION_COLUMNS.split(",")) out[key] = row[key];
  return present(out) as VehicleSubscription;
}

function must<T>(result: { data: T | null; error: unknown }): T | null {
  if (result.error) throw result.error;
  return result.data;
}

export class OperatorSubscriptionService implements OperatorSubscriptionStore {
  constructor(private readonly db: any) {}

  getUserId(token: string) {
    return getUserId(this.db, token);
  }

  async authorize(userId: string): Promise<string> {
    const operatorId = await getOperatorId(this.db, userId);
    if (!operatorId) throw new SubscriptionError(403, "No active operator is linked to this account.");
    if (!(await hasOperatorPermission(this.db, userId, operatorId, "vehicles.manage")))
      throw new SubscriptionError(403, "You are not authorized to manage vehicles for this operator.");
    return operatorId;
  }

  async listPlans(): Promise<SubscriptionPlan[]> {
    const { data, error } = await this.db
      .from("subscription_plans")
      .select(PLAN_COLUMNS)
      .eq("is_active", true)
      .order("months");
    if (error) throw error;
    return (data ?? []).map(present);
  }

  async list(operatorId: string, vehicleId: string | null): Promise<VehicleSubscription[]> {
    let query = this.db
      .from("vehicle_subscriptions")
      .select(SUBSCRIPTION_COLUMNS)
      .eq("operator_id", operatorId)
      .order("created_at", { ascending: false });
    if (vehicleId) query = query.eq("vehicle_id", vehicleId);
    const { data, error } = await query;
    if (error) throw error;
    return (data ?? []).map(present);
  }

  /**
   * A running subscription can only be upgraded to a longer plan, never renewed
   * at the same length or downgraded. While a payment is under review nothing else
   * can be bought, so approving it can never stack a shorter plan on top.
   */
  private async assertUpgrade(vehicleId: string, months: number) {
    const rows = must<{ status: string; months: number; ends_at: string | null }[]>(
      await this.db
        .from("vehicle_subscriptions")
        .select("status,months,ends_at")
        .eq("vehicle_id", vehicleId)
        .in("status", ["active", "payment_submitted"]),
    ) ?? [];
    if (rows.some((row) => row.status === "payment_submitted"))
      throw new SubscriptionError(409, "A payment for this vehicle is already under review.");

    const current = Math.max(
      0,
      ...rows.filter((row) => row.ends_at && new Date(row.ends_at) > new Date()).map((row) => row.months),
    );
    if (current && months <= current)
      throw new SubscriptionError(409, "This vehicle is already subscribed. You can only upgrade to a longer plan.");
  }

  /**
   * Starts a subscription for a vehicle. The amount is taken from the plan here,
   * never from the client. A free plan activates at once; a paid plan waits for payment.
   */
  async subscribe(operatorId: string, userId: string, vehicleId: string, planId: string) {
    const vehicle = must(
      await this.db.from("vehicles").select("id").eq("id", vehicleId).eq("operator_id", operatorId).maybeSingle(),
    );
    if (!vehicle) throw new SubscriptionError(404, "Vehicle not found.");
    const plan = must(
      await this.db.from("subscription_plans").select(PLAN_COLUMNS).eq("id", planId).eq("is_active", true).maybeSingle(),
    );
    if (!plan) throw new SubscriptionError(404, "This subscription plan is not available.");

    await this.assertUpgrade(vehicleId, plan.months);

    // A free plan is a trial: without this, free months could be chained forever.
    if (Number(plan.price) === 0) {
      const { data: used, error: usedError } = await this.db
        .from("vehicle_subscriptions")
        .select("id")
        .eq("vehicle_id", vehicleId)
        .eq("amount", 0)
        .in("status", ["active", "expired"])
        .limit(1);
      if (usedError) throw usedError;
      if (used?.length) throw new SubscriptionError(409, "The free plan has already been used for this vehicle.");
    }

    // One unpaid choice per vehicle: picking again replaces the earlier one.
    const { error: cancelError } = await this.db
      .from("vehicle_subscriptions")
      .update({ status: "cancelled" })
      .eq("vehicle_id", vehicleId)
      .eq("status", "pending_payment");
    if (cancelError) throw cancelError;

    const created = must(
      await this.db
        .from("vehicle_subscriptions")
        .insert({
          vehicle_id: vehicleId,
          operator_id: operatorId,
          plan_id: plan.id,
          plan_name: plan.name,
          months: plan.months,
          discount_percent: plan.discount_percent,
          amount: plan.price,
        })
        .select(SUBSCRIPTION_COLUMNS)
        .single(),
    )!;
    if (Number(created.amount) > 0) return present(created);

    const { data, error } = await this.db.rpc("activate_vehicle_subscription", { p_id: created.id, p_reviewer: userId });
    if (error) throw error;
    return toSubscription(data);
  }

  /** The UPI request for an unpaid subscription. The amount is the stored one. */
  async payment(operatorId: string, subscriptionId: string): Promise<SubscriptionPayment> {
    const sub = must(
      await this.db
        .from("vehicle_subscriptions")
        .select("id,vehicle_id,plan_name,months,amount,status,vehicle:vehicles(plate_no)")
        .eq("id", subscriptionId)
        .eq("operator_id", operatorId)
        .maybeSingle(),
    );
    if (!sub) throw new SubscriptionError(404, "Subscription not found.");
    if (sub.status !== "pending_payment" || Number(sub.amount) <= 0)
      throw new SubscriptionError(409, "This subscription is not awaiting payment.");
    await this.assertUpgrade(sub.vehicle_id, sub.months);

    const setting = must(await this.db.from("setting").select("text_value").eq("key", UPI_SETTING_KEY).maybeSingle());
    const upiId = setting?.text_value?.trim() ?? "";
    if (!isValidVpa(upiId))
      throw new SubscriptionError(409, "Subscription payments are not set up yet. Please contact support.");

    const amount = formatUpiAmount(Number(sub.amount));
    const reference = `SUB${sub.id.replace(/-/g, "").slice(0, 12).toUpperCase()}`;
    const uri = buildUpiUri({
      vpa: upiId,
      payeeName: PAYEE_NAME,
      amount,
      note: `Subscription ${sub.vehicle?.plate_no ?? ""} ${sub.plan_name}`.trim(),
      reference,
    });
    const qrSvg = await QRCode.toString(uri, { type: "svg", errorCorrectionLevel: "M", margin: 1, width: 256 });
    return {
      subscription_id: sub.id,
      plan_name: sub.plan_name,
      months: sub.months,
      plate_no: sub.vehicle?.plate_no ?? "",
      amount,
      currency: "INR",
      payee_name: PAYEE_NAME,
      upi_id: upiId,
      upi_uri: uri,
      qr_svg: qrSvg,
    };
  }

  async submitPayment(operatorId: string, subscriptionId: string, upiTransactionId: string) {
    const existing = must(
      await this.db
        .from("vehicle_subscriptions")
        .select("id,vehicle_id,months,status,amount")
        .eq("id", subscriptionId)
        .eq("operator_id", operatorId)
        .maybeSingle(),
    );
    if (!existing) throw new SubscriptionError(404, "Subscription not found.");
    if (existing.status === "pending_payment") await this.assertUpgrade(existing.vehicle_id, existing.months);

    // The status check sits in the update so a concurrent change cannot be overwritten.
    const { data, error } = await this.db
      .from("vehicle_subscriptions")
      .update({
        upi_transaction_id: upiTransactionId,
        payment_submitted_at: new Date().toISOString(),
        status: "payment_submitted",
      })
      .eq("id", subscriptionId)
      .eq("operator_id", operatorId)
      .eq("status", "pending_payment")
      .gt("amount", 0)
      .select(SUBSCRIPTION_COLUMNS)
      .maybeSingle();
    if (error) {
      if (errorCode(error) === "23505")
        throw new SubscriptionError(409, "This UPI transaction ID has already been submitted.");
      throw error;
    }
    if (!data) throw new SubscriptionError(409, "This subscription is not awaiting payment.");

    const { error: auditError } = await this.db.from("audit_log").insert({
      actor_id: null,
      action: "subscription.payment_submitted",
      entity: "vehicle_subscription",
      entity_id: subscriptionId,
      detail: { amount: Number(data.amount) },
    });
    if (auditError) console.error("Unable to write subscription payment audit:", auditError);
    return present(data);
  }
}
