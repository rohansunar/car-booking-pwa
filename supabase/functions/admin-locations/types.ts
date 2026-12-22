export type Location = {
  id: string;
  name: string;
  created_at: string;
};

export type LocationFields = {
  name?: string;
};

export interface LocationStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(): Promise<Location[]>;
  create(fields: LocationFields): Promise<Location | null>;
  update(locationId: string, fields: LocationFields): Promise<Location | null>;
  delete(locationId: string): Promise<boolean>;
}
