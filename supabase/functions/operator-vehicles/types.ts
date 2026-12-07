export type VehicleInput = { operator_id: string; plate_no: string; seat_count: number };

export interface OperatorVehicleStore {
  getUserId(token: string): Promise<string | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  getOperatorId(userId: string): Promise<string | null>;
  getVehicleOperatorId(vehicleId: string): Promise<string | null>;
  list(operatorId: string): Promise<unknown[]>;
  create(input: VehicleInput): Promise<unknown>;
  update(vehicleId: string, input: Pick<VehicleInput, "plate_no" | "seat_count">): Promise<unknown | null>;
  remove(vehicleId: string): Promise<boolean>;
}
