import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleAdminSubscriptionPlans } from "./handler.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminSubscriptionPlans(request, ctx.supabaseAdmin);
  }),
};
