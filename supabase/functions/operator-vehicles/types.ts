export type VehicleInput = { operator_id: string; plate_no: string; seat_count: number };

export interface OperatorVehicleStore {
  authorize(token: string, operatorId: string): Promise<boolean>;
  getOperatorId(vehicleId: string): Promise<string | null>;
  list(operatorId: string): Promise<unknown[]>;
  create(input: VehicleInput): Promise<unknown>;
  update(vehicleId: string, input: Pick<VehicleInput, "plate_no" | "seat_count">): Promise<unknown | null>;
  remove(vehicleId: string): Promise<boolean>;
}
