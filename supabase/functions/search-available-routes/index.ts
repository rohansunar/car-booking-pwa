import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { RouteSearchService } from "./route-search-service.ts";
import type { SearchInput } from "./types.ts";

export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    if (request.method !== "POST") {
      return Response.json({ error: "Use POST to search routes." }, { status: 405 });
    }

    let input: SearchInput;
    try {
      const body: unknown = await request.json();
      if (!body || typeof body !== "object" || Array.isArray(body)) {
        return Response.json({ error: "Request body must be a JSON object." }, { status: 400 });
      }
      input = body as SearchInput;
    } catch {
      return Response.json({ error: "Request body must be valid JSON." }, { status: 400 });
    }

    const from = typeof input.from === "string" ? input.from.trim() : "";
    const to = typeof input.to === "string" ? input.to.trim() : "";
    const travelDate = typeof input.travelDate === "string" ? input.travelDate : "";
    const minSeats = Number(input.minSeats);
    const timeZone = typeof input.timeZone === "string" && input.timeZone.trim() ? input.timeZone.trim() : "Asia/Kolkata";

    if (!from || !to) return Response.json({ error: "Both from and to are required." }, { status: 400 });
    if (from.length > 120 || to.length > 120) return Response.json({ error: "Route points must be 120 characters or fewer." }, { status: 400 });
    const travelDateValue = new Date(`${travelDate}T00:00:00.000Z`);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(travelDate) || Number.isNaN(travelDateValue.getTime()) || travelDateValue.toISOString().slice(0, 10) !== travelDate) {
      return Response.json({ error: "travelDate must be a valid YYYY-MM-DD date." }, { status: 400 });
    }
    if (!Number.isInteger(minSeats) || minSeats < 1 || minSeats > 100) {
      return Response.json({ error: "minSeats must be an integer between 1 and 100." }, { status: 400 });
    }
    try { new Intl.DateTimeFormat("en-US", { timeZone }); } catch {
      return Response.json({ error: "timeZone must be a valid IANA timezone." }, { status: 400 });
    }

    try {
      const service = new RouteSearchService(ctx.supabaseAdmin);
      const routes = await service.search({ from, to, travelDate, minSeats, timeZone });
      return Response.json({ routes });
    } catch (error) {
      console.error("search-available-routes failed:", error);
      if (typeof error === "object" && error !== null && "code" in error && error.code === "PGRST202") {
        return Response.json({
          error: "The route search database function is missing from PostgREST. Apply pending database migrations, then retry.",
        }, { status: 503 });
      }
      return Response.json({ error: "Unable to search available routes." }, { status: 500 });
    }
  }),
};
