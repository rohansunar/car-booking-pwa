import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { RouteSearchService } from "./route-search-service.ts";
import { searchRoutesSchema, validationDetails } from "./validation.ts";

export default {
  fetch: withSupabase({ auth: "none" }, async (request, ctx) => {
    if (request.method !== "POST") {
      return Response.json(
        { error: "Use POST to search routes." },
        { status: 405 },
      );
    }

    let body: unknown;
    try {
      body = await request.json();
    } catch {
      return Response.json(
        { error: "Request body must be valid JSON." },
        { status: 400 },
      );
    }

    const parsed = searchRoutesSchema.safeParse(body);
    if (!parsed.success) {
      return Response.json(
        {
          error: "Invalid route search details.",
          details: validationDetails(parsed.error.issues),
        },
        { status: 400 },
      );
    }

    try {
      const service = new RouteSearchService(ctx.supabaseAdmin);
      const routes = await service.search(parsed.data);
      return Response.json({ routes });
    } catch (error) {
      console.error("search-available-routes failed:", error);
      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "PGRST202"
      ) {
        return Response.json(
          {
            error:
              "The route search database function is missing from PostgREST. Apply pending database migrations, then retry.",
          },
          { status: 503 },
        );
      }
      return Response.json(
        { error: "Unable to search available routes." },
        { status: 500 },
      );
    }
  }),
};
