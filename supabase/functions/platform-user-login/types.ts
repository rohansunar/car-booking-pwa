export type PlatformLoginCredentials = { email: string; password: string };

export interface PlatformUserLoginStore {
  signIn(email: string, password: string): Promise<unknown | null>;
}
