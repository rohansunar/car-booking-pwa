import { corsHeaders } from "../_shared/cors.ts";
import type { PlatformAdminDashboardStore } from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

export async function handlePlatformAdminDashboard(request: Request, store: PlatformAdminDashboardStore): Promise<Response> {
  if (request.method === "OPTIONS") return new Response(null, { headers: corsHeaders });
  if (request.method !== "GET") return json({ error: "Use GET." }, 405);
  const token = request.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  try {
    const userId = await store.getUserId(token);
    if (!userId) return json({ error: "A valid bearer token is required." }, 401);
    if (!(await store.isPlatformAdmin(userId))) return json({ error: "Only platform administrators can view this dashboard." }, 403);
    return json(await store.getDashboard());
  } catch (error) {
    console.error("platform-admin-dashboard failed:", error);
    return json({ error: "Unable to load platform dashboard." }, 500);
  }
}
