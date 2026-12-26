// All email settings come from the environment, so development, staging and
// production differ only in their secrets. See functions/.env.example.

export type EmailConfig = {
  appEnv: "development" | "staging" | "production";
  fromName: string;
  fromAddress: string;
  /** Resend API key. */
  apiKey: string;
  /** Outside production: deliver every email to this address instead. */
  redirectTo?: string;
  appUrl?: string;
  supportEmail?: string;
};

export function readEmailConfig(env: (name: string) => string | undefined): EmailConfig {
  const optional = (name: string) => env(name)?.trim() || undefined;
  const required = (name: string) => {
    const value = optional(name);
    if (!value) throw new Error(`${name} is not set.`);
    return value;
  };

  const appEnv = required("APP_ENV");
  if (appEnv !== "development" && appEnv !== "staging" && appEnv !== "production") {
    throw new Error("APP_ENV must be development, staging or production.");
  }

  const redirectTo = optional("EMAIL_REDIRECT_TO");
  if (appEnv === "production" && redirectTo) {
    throw new Error("Production cannot use EMAIL_REDIRECT_TO.");
  }
  // Staging holds copies of real-looking data, so it must not reach real inboxes by accident.
  if (appEnv === "staging" && !redirectTo) {
    throw new Error("EMAIL_REDIRECT_TO is required in staging.");
  }

  return {
    appEnv,
    fromName: required("EMAIL_FROM_NAME"),
    fromAddress: required("EMAIL_FROM_ADDRESS"),
    apiKey: required("RESEND_API_KEY"),
    redirectTo,
    appUrl: optional("APP_BASE_URL"),
    supportEmail: optional("SUPPORT_EMAIL"),
  };
}
