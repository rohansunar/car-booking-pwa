import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleAdminVehicles } from "./handler.ts";
import { AdminVehicleService } from "./vehicle-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminVehicles(
      request,
      new AdminVehicleService(ctx.supabaseAdmin),
    );
  }),
};
