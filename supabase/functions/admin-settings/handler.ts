import { corsHeaders } from "../_shared/cors.ts";
import { z } from "zod";
import type { SettingCreateFields, SettingStore, SettingValue } from "./types.ts";
import {
  checkKnownText,
  settingCreateSchema,
  settingPatchSchema,
  validationDetails,
} from "./validation.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function databaseError(error: unknown): Response {
  const code =
    typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "";
  if (code === "23505")
    return json({ error: "A setting with this key already exists." }, 409);
  console.error("admin-settings failed:", error);
  return json({ error: "Unable to manage settings." }, 500);
}

export async function handleAdminSettings(
  request: Request,
  store: SettingStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (!["GET", "POST", "PATCH"].includes(request.method)) {
    return json({ error: "Use GET, POST, or PATCH." }, 405);
  }
  const token = request.headers
    .get("authorization")
    ?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  let settingKey: string | null = null;
  let fields: Record<string, unknown> | null = null;
  if (request.method === "PATCH") {
    settingKey = new URL(request.url).searchParams.get("key")?.trim() ?? null;
    if (!settingKey)
      return json({ error: "Provide a valid setting key." }, 400);
  }
  if (request.method === "POST" || request.method === "PATCH") {
    try {
      const value = await request.json();
      if (value && typeof value === "object" && !Array.isArray(value))
        fields = value as Record<string, unknown>;
    } catch {
      /* invalid JSON is handled below */
    }
    if (!fields)
      return json({ error: "Request body must be a JSON object." }, 400);
  }

  const parsed =
    request.method === "POST"
      ? settingCreateSchema.safeParse(fields)
      : request.method === "PATCH"
      ? settingPatchSchema.safeParse(fields)
      : null;
  if (parsed && !parsed.success) {
    return json(
      {
        error: "Invalid setting.",
        details: validationDetails(parsed.error.issues),
      },
      400,
    );
  }

  try {
    const userId = await store.getUserId(token);
    if (!userId)
      return json({ error: "A valid bearer token is required." }, 401);
    if (!(await store.isPlatformAdmin(userId)))
      return json(
        { error: "Only platform administrators can manage settings." },
        403,
      );

    if (request.method === "GET") {
      return json({ settings: await store.list() });
    }
    if (request.method === "POST") {
      const setting = await store.create(parsed!.data as SettingCreateFields);
      return setting
        ? json({ setting }, 201)
        : json({ error: "Setting could not be created." }, 500);
    }
    // A text setting keeps its format rule on edit: the key decides, not the body.
    const textCheck = z
      .object({ text_value: z.string().optional() })
      .superRefine((value, ctx) => checkKnownText(settingKey!, value.text_value, ctx))
      .safeParse(parsed!.data);
    if (!textCheck.success)
      return json(
        { error: "Invalid setting.", details: validationDetails(textCheck.error.issues) },
        400,
      );
    const setting = await store.update(settingKey!, parsed!.data as SettingValue);
    return setting
      ? json({ setting })
      : json({ error: "Setting not found." }, 404);
  } catch (error) {
    if (request.method === "GET") {
      console.error("admin-settings read failed:", error);
      return json({ error: "Unable to load settings." }, 500);
    }
    return databaseError(error);
  }
}
