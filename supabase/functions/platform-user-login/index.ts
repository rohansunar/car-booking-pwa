import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handlePlatformUserLogin } from "./handler.ts";
import { PlatformUserLoginService } from "./login-service.ts";

export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    return handlePlatformUserLogin(
      request,
      new PlatformUserLoginService(ctx.supabaseAdmin),
    );
  }),
};
