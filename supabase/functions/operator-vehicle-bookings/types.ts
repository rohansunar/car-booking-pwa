export type BookingPage = { bookings: unknown[]; total: number };

export interface OperatorVehicleBookingStore {
  getUserId(token: string): Promise<string | null>;
  getVehicleOperatorId(vehicleId: string): Promise<string | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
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
}
