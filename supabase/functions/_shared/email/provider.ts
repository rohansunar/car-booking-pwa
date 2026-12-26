import type { EmailConfig } from "./config.ts";

export type Email = {
  to: string;
  subject: string;
  html: string;
  text: string;
  /** Resend drops a repeat of the same email with this key. */
  idempotencyKey: string;
};

/** Sends one email and returns the provider's message id. Throws on failure. */
export type SendEmail = (email: Email) => Promise<string | null>;

/** Sends through Resend (https://resend.com). The sender domain must be verified there. */
export function createSender(config: EmailConfig): SendEmail {
  const from = `"${config.fromName.replace(/["\\\r\n]/g, "")}" <${config.fromAddress}>`;

  return async ({ to, subject, html, text, idempotencyKey }) => {
    const response = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${config.apiKey}`,
        "Content-Type": "application/json",
        "Idempotency-Key": idempotencyKey,
      },
      body: JSON.stringify({ from, to: [to], subject, html, text }),
      signal: AbortSignal.timeout(10_000),
    });
    const body = await response.json().catch(() => null);
    if (!response.ok) {
      throw new Error(`Resend ${response.status}: ${body?.message ?? "request failed"}`);
    }
    return body?.id ?? null;
  };
}
