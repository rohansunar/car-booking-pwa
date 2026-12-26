import type { EmailConfig } from "../_shared/email/config.ts";
import type { SendEmail } from "../_shared/email/provider.ts";
import {
  type Audience,
  type BookingContext,
  type EventType,
  isStillTrue,
  renderEmail,
} from "../_shared/email/templates.ts";

export type Notification = {
  id: string;
  booking_id: string;
  event_type: EventType;
  audience: Audience;
  recipient: string;
  attempts: number;
};

export type Outcome =
  | { status: "sent"; sent_at: string; provider_id: string | null; last_error: null }
  | { status: "skipped"; last_error: string }
  | { status: "pending"; next_attempt_at: string; last_error: string }
  | { status: "failed"; last_error: string };

export interface NotificationStore {
  claim(limit: number): Promise<Notification[]>;
  context(bookingId: string): Promise<BookingContext | null>;
  finish(id: string, outcome: Outcome): Promise<void>;
}

/** Minutes to wait after the first, second, ... failed attempt. */
const RETRY_MINUTES = [1, 5, 15, 60];

export async function dispatchNotifications(
  store: NotificationStore,
  send: SendEmail,
  config: EmailConfig,
): Promise<{ sent: number; skipped: number; retrying: number; failed: number }> {
  const totals = { sent: 0, skipped: 0, retrying: 0, failed: 0 };

  for (const item of await store.claim(20)) {
    let outcome: Outcome;
    try {
      const booking = await store.context(item.booking_id);
      if (!booking || !isStillTrue(item.event_type, booking)) {
        outcome = { status: "skipped", last_error: "booking changed before the email was sent" };
      } else {
        const email = renderEmail(item.event_type, item.audience, booking, config);
        const providerId = await send({
          ...email,
          to: config.redirectTo ?? item.recipient,
          subject: config.redirectTo ? `[${config.appEnv} to ${item.recipient}] ${email.subject}` : email.subject,
          idempotencyKey: item.id,
        });
        outcome = {
          status: "sent",
          sent_at: new Date().toISOString(),
          provider_id: providerId,
          last_error: null,
        };
      }
    } catch (error) {
      const reason = (error instanceof Error ? error.message : JSON.stringify(error)).slice(0, 1000);
      const wait = RETRY_MINUTES[item.attempts - 1];
      outcome = wait
        ? { status: "pending", next_attempt_at: new Date(Date.now() + wait * 60_000).toISOString(), last_error: reason }
        : { status: "failed", last_error: reason };
      console.error(
        `email ${item.id} (${item.event_type}, ${item.audience}) attempt ${item.attempts} ${
          wait ? "will retry" : "gave up"
        }: ${reason}`,
      );
    }

    totals[outcome.status === "pending" ? "retrying" : outcome.status]++;
    // One row that cannot be saved must not hold back the rest.
    try {
      await store.finish(item.id, outcome);
    } catch (error) {
      console.error(`email ${item.id}: could not record ${outcome.status}:`, error);
    }
  }
  return totals;
}
