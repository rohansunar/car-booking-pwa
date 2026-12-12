export type OperatorProfileInput = {
  display_name: string;
  phone: string | null;
  upi_id: string | null;
};

export interface OperatorProfileStore {
  getUserId(token: string): Promise<string | null>;
  getOperatorId(userId: string): Promise<string | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  getProfile(userId: string, operatorId: string): Promise<unknown | null>;
  saveProfile(
    userId: string,
    operatorId: string,
    input: OperatorProfileInput,
  ): Promise<unknown | null>;
}
