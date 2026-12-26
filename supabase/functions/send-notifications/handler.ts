import { readEmailConfig } from "../_shared/email/config.ts";
import type { SendEmail } from "../_shared/email/provider.ts";
import { dispatchNotifications, type NotificationStore } from "./dispatcher.ts";

export async function handleSendNotifications(
  request: Request,
  store: NotificationStore,
  createSender: (config: ReturnType<typeof readEmailConfig>) => SendEmail,
  env: (name: string) => string | undefined,
): Promise<Response> {
  if (request.method !== "POST") return Response.json({ error: "Use POST." }, { status: 405 });

  const secret = env("NOTIFICATIONS_SECRET");
  if (!secret || request.headers.get("x-notifications-secret") !== secret) {
    return Response.json({ error: "Not authorized." }, { status: 401 });
  }

  try {
    // Read before claiming, so a bad setting does not use up retry attempts.
    const config = readEmailConfig(env);
    return Response.json(await dispatchNotifications(store, createSender(config), config));
  } catch (error) {
    console.error("send-notifications failed:", error);
    return Response.json({ error: "Unable to send notifications." }, { status: 500 });
  }
}
