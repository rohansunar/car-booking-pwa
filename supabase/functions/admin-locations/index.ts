import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleAdminLocations } from "./handler.ts";
import { LocationService } from "./location-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminLocations(
      request,
      new LocationService(ctx.supabaseAdmin),
    );
  }),
};
