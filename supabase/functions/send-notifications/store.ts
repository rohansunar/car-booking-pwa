import type { BookingContext } from "../_shared/email/templates.ts";
import type { Notification, NotificationStore, Outcome } from "./dispatcher.ts";

export class SupabaseNotificationStore implements NotificationStore {
  constructor(private readonly db: any) {}

  async claim(limit: number): Promise<Notification[]> {
    const { data, error } = await this.db.rpc("claim_email_notifications", { p_limit: limit });
    if (error) throw error;
    return data ?? [];
  }

  async context(bookingId: string): Promise<BookingContext | null> {
    const { data, error } = await this.db.rpc("booking_email_context", { p_booking: bookingId });
    if (error) throw error;
    return data;
  }

  async finish(id: string, outcome: Outcome): Promise<void> {
    const { error } = await this.db.from("email_notifications").update(outcome).eq("id", id);
    if (error) throw error;
  }
}
