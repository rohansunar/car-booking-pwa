// All email settings come from the environment, so development, staging and
// production differ only in their secrets. See functions/.env.example.

export type ProviderConfig =
  | { kind: "resend"; apiKey: string }
  | { kind: "smtp"; host: string; port: number; secure: boolean; user?: string; password?: string }
  | { kind: "log" };

export type EmailConfig = {
  appEnv: "development" | "staging" | "production";
  fromName: string;
  fromAddress: string;
  provider: ProviderConfig;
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

  const kind = required("EMAIL_PROVIDER");
  let provider: ProviderConfig;
  if (kind === "resend") {
    provider = { kind, apiKey: required("RESEND_API_KEY") };
  } else if (kind === "smtp") {
    const port = Number(required("SMTP_PORT"));
    if (!Number.isInteger(port) || port < 1) throw new Error("SMTP_PORT must be a port number.");
    provider = {
      kind,
      host: required("SMTP_HOST"),
      port,
      secure: optional("SMTP_SECURE") === "true",
      user: optional("SMTP_USER"),
      password: optional("SMTP_PASSWORD"),
    };
  } else if (kind === "log") {
    provider = { kind };
  } else {
    throw new Error("EMAIL_PROVIDER must be resend, smtp or log.");
  }

  const redirectTo = optional("EMAIL_REDIRECT_TO");
  if (appEnv === "production" && (provider.kind === "log" || redirectTo)) {
    throw new Error("Production cannot use EMAIL_PROVIDER=log or EMAIL_REDIRECT_TO.");
  }
  // Staging holds copies of real-looking data, so it must not reach real inboxes by accident.
  if (appEnv === "staging" && !redirectTo) {
    throw new Error("EMAIL_REDIRECT_TO is required in staging.");
  }

  return {
    appEnv,
    fromName: required("EMAIL_FROM_NAME"),
    fromAddress: required("EMAIL_FROM_ADDRESS"),
    provider,
    redirectTo,
    appUrl: optional("APP_BASE_URL"),
    supportEmail: optional("SUPPORT_EMAIL"),
  };
}
