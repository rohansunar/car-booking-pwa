export type VehicleLayoutFields = {
  name: string;
  seat_count: number;
  seat_rows: unknown[][];
};

export type LayoutImages = {
  vehicle_image?: File | null;
  seat_layout_image?: File | null;
};

export interface AdminVehicleLayoutStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(): Promise<unknown[]>;
  create(fields: VehicleLayoutFields, images: LayoutImages): Promise<unknown>;
  update(
    layoutId: string,
    fields: Partial<VehicleLayoutFields>,
    images: LayoutImages,
  ): Promise<unknown | null>;
  remove(layoutId: string): Promise<boolean>;
}
