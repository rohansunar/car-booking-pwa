import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { SettingService } from "./setting-service.ts";
import { handleAdminSettings } from "./handler.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminSettings(
      request,
      new SettingService(ctx.supabaseAdmin),
    );
  }),
};
