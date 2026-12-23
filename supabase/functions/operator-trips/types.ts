export type TripFields = {
  operating_days: number[] | null;
  time_zone: string;
};

export type CreateTripInput = TripFields & {
  vehicle_id: string;
  operator_id: string;
};

export interface OperatorTripStore {
  getUserId(token: string): Promise<string | null>;
  getVehicleOperatorId(vehicleId: string): Promise<string | null>;
  getTripOperatorId(tripId: string): Promise<string | null>;
  getTripScheduleType(tripId: string): Promise<"once" | "recurring" | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  list(vehicleId: string): Promise<unknown[]>;
  create(input: CreateTripInput): Promise<unknown>;
  update(tripId: string, input: Partial<TripFields>): Promise<unknown | null>;
  remove(tripId: string): Promise<boolean>;
}
