import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleOperatorVehicleBookings } from "./handler.ts";
import { OperatorVehicleBookingService } from "./booking-service.ts";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, ctx) => {
    return handleOperatorVehicleBookings(
      request,
      new OperatorVehicleBookingService(ctx.supabaseAdmin),
    );
  }),
};
