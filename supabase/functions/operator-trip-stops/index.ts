import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleOperatorTripStops } from "./handler.ts";
import { OperatorTripStopService } from "./stop-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleOperatorTripStops(
      request,
      new OperatorTripStopService(ctx.supabaseAdmin),
    );
  }),
};
