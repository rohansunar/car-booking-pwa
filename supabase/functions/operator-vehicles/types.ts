export type VehicleStatus =
  | "draft"
  | "pending"
  | "approved"
  | "active"
  | "suspended";
export type VehicleInput = {
  operator_id: string;
  plate_no: string;
  vehicle_layout_id: string;
  status?: "draft" | "pending";
};

export interface OperatorVehicleStore {
  getUserId(token: string): Promise<string | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  getOperatorId(userId: string): Promise<string | null>;
  getVehicleOperatorId(vehicleId: string): Promise<string | null>;
  list(operatorId: string): Promise<unknown[]>;
  create(input: VehicleInput): Promise<unknown>;
  update(
    vehicleId: string,
    input: Pick<VehicleInput, "plate_no" | "vehicle_layout_id" | "status">,
  ): Promise<unknown | null>;
  remove(vehicleId: string): Promise<boolean>;
}
