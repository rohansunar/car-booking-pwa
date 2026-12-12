import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleOperatorTrips } from "./handler.ts";
import { OperatorTripService } from "./trip-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleOperatorTrips(
      request,
      new OperatorTripService(ctx.supabaseAdmin),
    );
  }),
};
