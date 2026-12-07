import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleOperatorVehicles } from "./handler.ts";
import { OperatorVehicleService } from "./vehicle-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    const userId = typeof ctx.userClaims?.id === "string" ? ctx.userClaims.id : "";
    return handleOperatorVehicles(request, new OperatorVehicleService(ctx.supabaseAdmin), userId);
  }),
};
