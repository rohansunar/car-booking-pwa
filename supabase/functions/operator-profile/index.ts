import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleOperatorProfile } from "./handler.ts";
import { OperatorProfileService } from "./profile-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleOperatorProfile(
      request,
      new OperatorProfileService(ctx.supabaseAdmin),
    );
  }),
};
