import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleAdminOperators } from "./handler.ts";
import { OperatorService } from "./operator-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleAdminOperators(
      request,
      new OperatorService(ctx.supabaseAdmin),
    );
  }),
};
