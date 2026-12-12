import { corsHeaders } from "../_shared/cors.ts";
import type { PlatformUserLoginStore } from "./types.ts";
import { loginSchema } from "./validation.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

export async function handlePlatformUserLogin(
  request: Request,
  store: PlatformUserLoginStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (request.method !== "POST") return json({ error: "Use POST." }, 405);
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    return json({ error: "Request body must be valid JSON." }, 400);
  }
  const parsed = loginSchema.safeParse(body);
  if (!parsed.success)
    return json({ error: "Provide a valid email and password." }, 400);
  try {
    const session = await store.signIn(parsed.data.email, parsed.data.password);
    return session
      ? json(session)
      : json({ error: "Invalid email or password." }, 401);
  } catch (error) {
    console.error("platform-user-login failed:", error);
    return json({ error: "Unable to sign in." }, 500);
  }
}
