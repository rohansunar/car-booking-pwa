import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { BookingService } from "./booking-service.ts";
import { handleCreateBooking } from "./handler.ts";

export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    return handleCreateBooking(request, new BookingService(ctx.supabaseAdmin));
  }),
};
