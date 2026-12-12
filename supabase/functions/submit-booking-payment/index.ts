import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { BookingPaymentService } from "./booking-payment-service.ts";
import { handleSubmitBookingPayment } from "./handler.ts";

export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    return handleSubmitBookingPayment(
      request,
      new BookingPaymentService(ctx.supabaseAdmin),
    );
  }),
};
