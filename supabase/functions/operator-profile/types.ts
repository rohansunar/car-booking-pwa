export type OperatorProfileInput = {
  display_name: string;
  phone: string | null;
  upi_id: string | null;
};

export type OperatorAccount = {
  id: string;
  email: string | null;
  display_name: string | null;
  phone: string | null;
  metadata: Record<string, unknown>;
};

export interface OperatorProfileStore {
  getAccount(token: string): Promise<OperatorAccount | null>;
  getOperatorId(userId: string): Promise<string | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  getProfile(
    account: OperatorAccount,
    operatorId: string,
  ): Promise<unknown | null>;
  saveProfile(
    account: OperatorAccount,
    operatorId: string,
    input: OperatorProfileInput,
  ): Promise<unknown | null>;
}
