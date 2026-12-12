import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleAdminVehicleLayouts } from "./handler.ts";
import { AdminVehicleLayoutService } from "./layout-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminVehicleLayouts(
      request,
      new AdminVehicleLayoutService(ctx.supabaseAdmin),
    );
  }),
};
