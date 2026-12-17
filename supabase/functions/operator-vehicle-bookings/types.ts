export type BookingPage = { bookings: unknown[]; total: number };
export type PaymentDecision = "confirm" | "reject";
export type PaymentStatus = "not_submitted" | "submitted" | "verified" | "rejected";

export interface OperatorVehicleBookingStore {
  getUserId(token: string): Promise<string | null>;
  getVehicleOperatorId(vehicleId: string): Promise<string | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  authorizePaymentReview(userId: string, operatorId: string): Promise<boolean>;
  list(
    vehicleId: string,
    operatorId: string,
    limit: number,
    offset: number,
  ): Promise<BookingPage>;
  get(
    vehicleId: string,
    operatorId: string,
    bookingId: string,
  ): Promise<unknown | null>;
  reviewPayment(
    vehicleId: string,
    operatorId: string,
    bookingId: string,
    actorId: string,
    decision: PaymentDecision,
  ): Promise<PaymentStatus | null>;
}
