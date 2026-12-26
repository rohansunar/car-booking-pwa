export type Setting = {
  key: string;
  int_value: number | null;
  text_value: string | null;
  updated_at: string;
};

/** A setting holds a number or a text value, never both. */
export type SettingValue =
  | { int_value: number; text_value?: undefined }
  | { text_value: string; int_value?: undefined };

export type SettingCreateFields = SettingValue & { key: string };

export interface SettingStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(): Promise<Setting[]>;
  create(fields: SettingCreateFields): Promise<Setting | null>;
  update(key: string, fields: SettingValue): Promise<Setting | null>;
}
