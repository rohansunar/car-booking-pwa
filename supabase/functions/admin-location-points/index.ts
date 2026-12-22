import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleAdminLocationPoints } from "./handler.ts";
import { LocationPointService } from "./location-point-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminLocationPoints(
      request,
      new LocationPointService(ctx.supabaseAdmin),
    );
  }),
};
