import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type {
  AdminVehicleLayoutStore,
  LayoutImages,
  VehicleLayoutFields,
} from "./types.ts";
import {
  layoutFieldsSchema,
  layoutPatchSchema,
  validImage,
  validationDetails,
} from "./validation.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

function databaseError(error: unknown, method: string): Response {
  const code =
    typeof error === "object" && error !== null && "code" in error
      ? String(error.code)
      : "";
  if (code === "23505")
    return json(
      { error: "A layout with this seat_count already exists." },
      409,
    );
  if (code === "23503")
    return json(
      { error: "This layout is assigned to one or more vehicles." },
      409,
    );
  console.error("admin-vehicle-layouts failed:", error);
  return json(
    {
      error:
        method === "DELETE"
          ? "Unable to delete vehicle layout."
          : "Unable to save vehicle layout.",
    },
    500,
  );
}

export async function handleAdminVehicleLayouts(
  request: Request,
  store: AdminVehicleLayoutStore,
): Promise<Response> {
  if (request.method === "OPTIONS")
    return new Response(null, { headers: corsHeaders });
  if (!["GET", "POST", "PATCH", "DELETE"].includes(request.method))
    return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);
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
        { error: "Only platform administrators can manage vehicle layouts." },
        403,
      );

    if (request.method === "GET") return json({ layouts: await store.list() });
    const layoutId = new URL(request.url).searchParams.get("layout_id");
    if (request.method !== "POST" && !isUuid(layoutId))
      return json({ error: "Provide a valid layout_id." }, 400);
    if (request.method === "DELETE") {
      return (await store.remove(layoutId!))
        ? json({ deleted: true })
        : json({ error: "Vehicle layout not found." }, 404);
    }
    const form = await readForm(request);
    if (!form)
      return json({ error: "Request body must be multipart form data." }, 400);
    const images = parseImages(form);
    if (images instanceof Response) return images;

    if (request.method === "POST") {
      const parsed = layoutFieldsSchema.safeParse(parseFields(form));
      if (!parsed.success)
        return json(
          {
            error: "Invalid vehicle layout details.",
            details: validationDetails(parsed.error.issues),
          },
          400,
        );
      return json(
        {
          layout: await store.create(
            parsed.data as VehicleLayoutFields,
            images,
          ),
        },
        201,
      );
    }
    if (request.method === "PATCH") {
      const parsed = layoutPatchSchema.safeParse(parseFields(form));
      if (!parsed.success)
        return json(
          {
            error: "Invalid vehicle layout details.",
            details: validationDetails(parsed.error.issues),
          },
          400,
        );
      if (
        !Object.keys(parsed.data).length &&
        !images.vehicle_image &&
        !images.seat_layout_image
      ) {
        return json(
          { error: "Provide layout fields or an image to update." },
          400,
        );
      }
      const layout = await store.update(layoutId!, parsed.data, images);
      return layout
        ? json({ layout })
        : json({ error: "Vehicle layout not found." }, 404);
    }
    return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);
  } catch (error) {
    return databaseError(error, request.method);
  }
}

async function readForm(request: Request): Promise<FormData | null> {
  if (
    !request.headers
      .get("content-type")
      ?.toLowerCase()
      .includes("multipart/form-data")
  )
    return null;
  try {
    return await request.formData();
  } catch {
    return null;
  }
}

function parseFields(form: FormData): Record<string, unknown> {
  const fields: Record<string, unknown> = {};
  if (form.has("name")) fields.name = form.get("name");
  if (form.has("seat_count")) fields.seat_count = form.get("seat_count");
  if (form.has("seat_rows")) {
    try {
      fields.seat_rows = JSON.parse(String(form.get("seat_rows")));
    } catch {
      fields.seat_rows = null;
    }
  }
  return fields;
}

function parseImages(form: FormData): LayoutImages | Response {
  const vehicleImage = form.get("vehicle_image");
  const seatLayoutImage = form.get("seat_layout_image");
  for (const [field, value] of [
    ["vehicle_image", vehicleImage],
    ["seat_layout_image", seatLayoutImage],
  ] as const) {
    if (value === null) continue;
    if (!validImage(value))
      return json(
        { error: `${field} must be a JPEG, PNG, or WebP image up to 5 MB.` },
        400,
      );
  }
  return {
    vehicle_image: vehicleImage as File | null,
    seat_layout_image: seatLayoutImage as File | null,
  };
}
