import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleOperatorTripFares } from "./handler.ts";
import { OperatorTripFareService } from "./fare-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleOperatorTripFares(
      request,
      new OperatorTripFareService(ctx.supabaseAdmin),
    );
  }),
};
