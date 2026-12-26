import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleAdminVehicleSubscriptions } from "./handler.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminVehicleSubscriptions(request, ctx.supabaseAdmin);
  }),
};
