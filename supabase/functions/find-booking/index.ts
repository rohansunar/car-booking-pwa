import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleFindBooking } from "./handler.ts";
import { FindBookingService } from "./service.ts";

// Public and read-only: finds a booking by its customer-facing reference.
export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    return handleFindBooking(request, new FindBookingService(ctx.supabaseAdmin));
  }),
};
