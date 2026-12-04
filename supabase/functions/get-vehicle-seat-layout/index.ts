import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleGetVehicleSeatLayout } from "./handler.ts";
import { VehicleSeatLayoutService } from "./vehicle-seat-layout-service.ts";

export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    const reader = new VehicleSeatLayoutService(ctx.supabaseAdmin);
    return handleGetVehicleSeatLayout(request, reader);
  }),
};
