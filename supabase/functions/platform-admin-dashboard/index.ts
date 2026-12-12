import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handlePlatformAdminDashboard } from "./handler.ts";
import { PlatformAdminDashboardService } from "./dashboard-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handlePlatformAdminDashboard(
      request,
      new PlatformAdminDashboardService(ctx.supabaseAdmin),
    );
  }),
};
