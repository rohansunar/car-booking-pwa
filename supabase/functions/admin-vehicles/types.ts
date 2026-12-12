export type VehicleStatus =
  | "draft"
  | "pending"
  | "approved"
  | "active"
  | "suspended";

export type AdminVehicleFields = {
  plate_no?: string;
  vehicle_layout_id?: string;
  status?: VehicleStatus;
};

export interface AdminVehicleStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(): Promise<unknown[]>;
  update(
    vehicleId: string,
    fields: AdminVehicleFields,
  ): Promise<unknown | null>;
}
