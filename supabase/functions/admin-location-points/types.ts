export type LocationPoint = {
  id: string;
  location_id: string;
  point_type: "pickup" | "dropoff" | "both";
  name: string;
  is_active: boolean;
  display_order: number;
  created_at: string;
};

export type LocationPointFields = {
  location_id?: string;
  point_type?: "pickup" | "dropoff" | "both";
  name?: string;
  is_active?: boolean;
  display_order?: number;
};

export interface LocationPointStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(locationId?: string): Promise<LocationPoint[]>;
  create(fields: LocationPointFields): Promise<LocationPoint | null>;
  update(locationPointId: string, fields: LocationPointFields): Promise<LocationPoint | null>;
  delete(locationPointId: string): Promise<boolean>;
}
