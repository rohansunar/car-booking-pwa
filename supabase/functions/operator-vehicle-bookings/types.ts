export type BookingPage = { bookings: unknown[]; total: number };
export type PaymentDecision = "confirm" | "reject";
export type PaymentStatus = "not_submitted" | "submitted" | "verified" | "rejected";

/**
 * What the operator sees in the bookings list:
 * - review: payment submitted, waiting for the operator to confirm or reject it
 * - confirmed: payment verified and the booking is still running
 * - cancelled: payment verified, then the booking was cancelled
 */
export type BookingState = "review" | "confirmed" | "cancelled";

/** Optional list filters. Dates are travel dates (YYYY-MM-DD), inclusive. */
export type BookingFilters = { from?: string; to?: string; state?: BookingState };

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
    filters: BookingFilters,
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
    reason: string | null,
  ): Promise<PaymentStatus | null>;
}
