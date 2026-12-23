export type Setting = {
  key: string;
  int_value: number;
  updated_at: string;
};

export type SettingFields = {
  key?: string;
  int_value?: number;
};

export interface SettingStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(): Promise<Setting[]>;
  create(fields: Required<SettingFields>): Promise<Setting | null>;
  update(
    key: string,
    fields: Required<Pick<SettingFields, "int_value">>,
  ): Promise<Setting | null>;
}
