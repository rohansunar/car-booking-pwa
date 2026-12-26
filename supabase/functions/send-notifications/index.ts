import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { createSender } from "../_shared/email/provider.ts";
import { handleSendNotifications } from "./handler.ts";
import { SupabaseNotificationStore } from "./store.ts";

// Called every minute by the database when emails are due.
export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    return handleSendNotifications(
      request,
      new SupabaseNotificationStore(ctx.supabaseAdmin),
      createSender,
      (name) => Deno.env.get(name),
    );
  }),
};
