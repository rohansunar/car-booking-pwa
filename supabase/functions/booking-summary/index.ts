import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { handleBookingSummary } from "./handler.ts";
import { BookingSummaryService } from "./summary-service.ts";

// Public and read-only: nothing is written, and the only customer details in
// the response are the ones the caller sent.
export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    return handleBookingSummary(request, new BookingSummaryService(ctx.supabaseAdmin));
  }),
};
