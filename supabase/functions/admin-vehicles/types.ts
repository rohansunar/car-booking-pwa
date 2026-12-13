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

export type AdminVehicleTrip = {
  id: string;
  status: string;
  departs_at: string | null;
  arrives_at: string | null;
  operating_days: number[] | null;
  time_zone: string;
  driver: { full_name: string | null; phone: string | null } | null;
  stops: Array<{
    stop_order: number;
    arrives_at: string | null;
    departs_at: string | null;
    arrives_time: string | null;
    departs_time: string | null;
    location: { name: string; city: string } | null;
  }>;
  seat_fares: Array<{
    from_stop_order: number;
    to_stop_order: number;
    seat_code: string;
    price: number | string;
  }>;
};

export interface AdminVehicleStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(): Promise<unknown[]>;
  listTrips(vehicleId: string): Promise<AdminVehicleTrip[]>;
  update(
    vehicleId: string,
    fields: AdminVehicleFields,
  ): Promise<unknown | null>;
}
