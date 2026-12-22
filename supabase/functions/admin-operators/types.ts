export type Operator = {
  id: string;
  owner_id: string;
  display_name: string | null;
  phone: string | null;
  upi_id: string | null;
  status: string;
  created_at: string;
};

export type OperatorFields = {
  upi_id?: string;
  status?: string;
};

export interface OperatorStore {
  getUserId(token: string): Promise<string | null>;
  isPlatformAdmin(userId: string): Promise<boolean>;
  list(): Promise<Operator[]>;
  create(ownerId: string, fields: OperatorFields): Promise<Operator | null>;
  update(
    operatorId: string,
    fields: OperatorFields,
  ): Promise<Operator | null>;
  delete(operatorId: string): Promise<boolean>;
}
