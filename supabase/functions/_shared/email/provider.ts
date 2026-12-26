import { lookup } from "node:dns/promises";
import nodemailer from "nodemailer";
import type { EmailConfig } from "./config.ts";

export type Email = {
  to: string;
  subject: string;
  html: string;
  text: string;
  /** Lets a provider that supports it drop a repeat of the same email. */
  idempotencyKey: string;
};

/** Sends one email and returns the provider's message id. Throws on failure. */
export type SendEmail = (email: Email) => Promise<string | null>;

export function createSender(config: EmailConfig): SendEmail {
  const { provider } = config;
  const from = `"${config.fromName.replace(/["\\\r\n]/g, "")}" <${config.fromAddress}>`;

  if (provider.kind === "log") {
    return (email) => {
      console.log(`[email not sent] to=${email.to} subject=${email.subject}\n${email.text}`);
      return Promise.resolve(null);
    };
  }

  if (provider.kind === "resend") {
    return async ({ to, subject, html, text, idempotencyKey }) => {
      const response = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${provider.apiKey}`,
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

  return async ({ to, subject, html, text }) => {
    // Nodemailer's own DNS query fails in the Edge runtime, so resolve here and
    // keep the host name for the certificate check.
    const { address } = await lookup(provider.host);
    const transport = nodemailer.createTransport({
      host: address,
      port: provider.port,
      secure: provider.secure,
      tls: { servername: provider.host },
      auth: provider.user ? { user: provider.user, pass: provider.password } : undefined,
      connectionTimeout: 10_000,
      socketTimeout: 10_000,
    });
    const info = await transport.sendMail({ from, to, subject, html, text });
    return info.messageId ?? null;
  };
}
