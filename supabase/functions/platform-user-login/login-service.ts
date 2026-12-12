import type { PlatformUserLoginStore } from "./types.ts";

export class PlatformUserLoginService implements PlatformUserLoginStore {
  constructor(private readonly db: any) {}

  async signIn(email: string, password: string): Promise<unknown | null> {
    const { data: session, error: signInError } =
      await this.db.auth.signInWithPassword({
        email,
        password,
      });
    if (signInError || !session.session) return null;
    return {
      access_token: session.session.access_token,
      refresh_token: session.session.refresh_token,
      expires_at: session.session.expires_at,
      expires_in: session.session.expires_in,
      token_type: session.session.token_type,
      user: { id: session.user.id, email: session.user.email },
    };
  }
}
