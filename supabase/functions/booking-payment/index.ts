import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleBookingPayment } from "./handler.ts";
import { BookingPaymentService } from "./payment-service.ts";

// Public and read-only: returns the UPI payment request for a held guest booking.
export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    return handleBookingPayment(request, new BookingPaymentService(ctx.supabaseAdmin));
  }),
};
