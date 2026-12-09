export type TripFields = {
  origin: string;
  destination: string;
  departs_at: string | null;
  arrives_at: string | null;
  departure_time: string | null;
  arrival_time: string | null;
  operating_days: number[] | null;
  service_start_date: string | null;
  service_end_date: string | null;
  time_zone: string;
  status: "draft" | "scheduled" | "completed" | "cancelled";
  driver_user_id: string | null;
};

export type CreateTripInput = TripFields & { vehicle_id: string; operator_id: string };

export interface OperatorTripStore {
  getUserId(token: string): Promise<string | null>;
  getVehicleOperatorId(vehicleId: string): Promise<string | null>;
  getTripOperatorId(tripId: string): Promise<string | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  list(vehicleId: string): Promise<unknown[]>;
  create(input: CreateTripInput): Promise<unknown>;
  update(tripId: string, input: Partial<TripFields>): Promise<unknown | null>;
  remove(tripId: string): Promise<boolean>;
}
