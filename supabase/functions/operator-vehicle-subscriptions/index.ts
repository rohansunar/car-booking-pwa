import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleOperatorVehicleSubscriptions } from "./handler.ts";
import { OperatorSubscriptionService } from "./subscription-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleOperatorVehicleSubscriptions(request, new OperatorSubscriptionService(ctx.supabaseAdmin));
  }),
};
