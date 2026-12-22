import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";

export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    if (request.method !== "GET") {
      return Response.json(
        { error: "Use GET to get locations." },
        { status: 405 },
      );
    }

    try {
      const { data, error } = await ctx.supabaseAdmin.rpc("get_locations");
      if (error) throw error;
      return Response.json({ locations: data });
    } catch (error) {
      console.error("get-locations failed:", error);
      return Response.json(
        { error: "Unable to get locations." },
        { status: 500 },
      );
    }
  }),
};