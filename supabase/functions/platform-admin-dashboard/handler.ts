import { corsHeaders } from "../_shared/cors.ts";
import type {
  AdminRecordResource,
  PlatformAdminDashboardStore,
} from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

export async function handlePlatformAdminDashboard(
  request: Request,
  store: PlatformAdminDashboardStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET") return json({ error: "Use GET." }, 405);
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    if (!(await store.isPlatformAdmin(userId)))
      return json(
        { error: "Only platform administrators can view this dashboard." },
        403,
      );
    const url = new URL(request.url);
    const resource = url.searchParams.get("resource");
    if (resource) {
      if (!["operators", "vehicles", "bookings"].includes(resource)) {
        return json(
          { error: "Resource must be operators, vehicles, or bookings." },
          400,
        );
      }
      const page = parsePositiveInteger(url.searchParams.get("page"), 1);
      const pageSize = parsePositiveInteger(
        url.searchParams.get("page_size"),
        10,
      );
      if (!page || !pageSize || pageSize > 100) {
        return json(
          {
            error:
              "Page must be positive and page_size must be between 1 and 100.",
          },
          400,
        );
      }
      return json(
        await store.listRecords(
          resource as AdminRecordResource,
          page,
          pageSize,
        ),
      );
    }
    return json(await store.getDashboard());
  } catch (error) {
    console.error("platform-admin-dashboard failed:", error);
    return json({ error: "Unable to load platform dashboard." }, 500);
  }
}

function parsePositiveInteger(
  value: string | null,
  fallback: number,
): number | null {
  if (value === null) return fallback;
  if (!/^\d+$/.test(value)) return null;
  const parsed = Number(value);
  return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : null;
}
