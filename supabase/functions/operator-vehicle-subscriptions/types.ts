export type SubscriptionPlan = {
  id: string;
  name: string;
  months: number;
  base_price: number;
  discount_percent: number;
  price: number;
};

export type VehicleSubscription = {
  id: string;
  vehicle_id: string;
  plan_id: string;
  plan_name: string;
  months: number;
  discount_percent: number;
  amount: number;
  status: string;
  payment_submitted_at: string | null;
  starts_at: string | null;
  ends_at: string | null;
  created_at: string;
};

export type SubscriptionPayment = {
  subscription_id: string;
  plan_name: string;
  months: number;
  plate_no: string;
  /** Payable amount in INR, two decimal places. */
  amount: string;
  currency: "INR";
  payee_name: string;
  upi_id: string;
  upi_uri: string;
  /** QR code of `upi_uri`, as an SVG document. */
  qr_svg: string;
};

/** A failure the caller can act on; the message is safe to show. */
export class SubscriptionError extends Error {
  constructor(readonly status: 400 | 403 | 404 | 409, message: string) {
    super(message);
  }
}

export interface OperatorSubscriptionStore {
  getUserId(token: string): Promise<string | null>;
  /** The caller's operator, or throws 403 if they may not manage vehicles. */
  authorize(userId: string): Promise<string>;
  listPlans(): Promise<SubscriptionPlan[]>;
  list(operatorId: string, vehicleId: string | null): Promise<VehicleSubscription[]>;
  subscribe(operatorId: string, userId: string, vehicleId: string, planId: string): Promise<VehicleSubscription>;
  payment(operatorId: string, subscriptionId: string): Promise<SubscriptionPayment>;
  submitPayment(operatorId: string, subscriptionId: string, upiTransactionId: string): Promise<VehicleSubscription>;
}
