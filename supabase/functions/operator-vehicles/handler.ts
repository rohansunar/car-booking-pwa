import { corsHeaders } from "../_shared/cors.ts";
import { isUuid } from "../_shared/request.ts";
import type { OperatorVehicleStore, VehicleInput } from "./types.ts";

function json(body: unknown, status = 200): Response {
  return Response.json(body, { status, headers: corsHeaders });
}

export function parseVehicleFields(value: Record<string, unknown>): Pick<VehicleInput, "plate_no" | "seat_count"> | null {
  const plate = typeof value.plate_no === "string" ? value.plate_no.trim().toUpperCase() : "";
  const seats = value.seat_count;
  if (!plate || plate.length > 20 || !Number.isInteger(seats) || (seats as number) < 1 || (seats as number) > 100) return null;
  return { plate_no: plate, seat_count: seats as number };
}

function databaseError(error: unknown): Response {
  const code = typeof error === "object" && error !== null && "code" in error ? String(error.code) : "";
  if (code === "23505") return json({ error: "A vehicle with this plate number already exists for the operator." }, 409);
  if (code === "23503") return json({ error: "The selected seat_count has no vehicle layout, or the vehicle is in use." }, 409);
  console.error("operator-vehicles failed:", error);
  return json({ error: "Unable to save operator vehicle details." }, 500);
}

export async function handleOperatorVehicles(request: Request, store: OperatorVehicleStore): Promise<Response> {
  if (request.method === "OPTIONS") return new Response(null, { headers: corsHeaders });
  const url = new URL(request.url);
  const auth = request.headers.get("authorization") ?? "";
  const token = auth.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "A valid bearer token is required." }, 401);

  if (request.method === "GET" || request.method === "POST") {
    const body = request.method === "POST" ? await readBody(request) : null;
    if (request.method === "POST" && !body) return json({ error: "Request body must be valid JSON." }, 400);
    try {
      const userId = await store.getUserId(token);
      if (!userId) return json({ error: "A valid bearer token is required." }, 401);
      const operatorId = await store.getOperatorId(userId);
      if (!operatorId) return json({ error: "No active operator is linked to this account." }, 403);
      if (!(await store.authorize(userId, operatorId))) return json({ error: "You are not authorized to manage vehicles for this operator." }, 403);
      if (request.method === "GET") return json({ vehicles: await store.list(operatorId) });
      const fields = parseVehicleFields(body!);
      if (!fields) return json({ error: "Provide a plate_no (up to 20 characters) and a valid seat_count." }, 400);
      const vehicle = await store.create({ operator_id: operatorId, ...fields });
      return json({ vehicle }, 201);
    } catch (error) { return databaseError(error); }
  }

  if (request.method === "PATCH" || request.method === "DELETE") {
    const vehicleId = url.searchParams.get("vehicle_id");
    if (!isUuid(vehicleId)) return json({ error: "Provide a valid vehicle_id." }, 400);
    const body = request.method === "PATCH" ? await readBody(request) : null;
    if (request.method === "PATCH" && !body) return json({ error: "Request body must be valid JSON." }, 400);
    const fields = request.method === "PATCH" && body ? parseVehicleFields(body) : null;
    if (request.method === "PATCH" && !fields) return json({ error: "Provide a plate_no (up to 20 characters) and a valid seat_count." }, 400);
    try {
      const userId = await store.getUserId(token);
      if (!userId) return json({ error: "A valid bearer token is required." }, 401);
      const operatorId = await store.getVehicleOperatorId(vehicleId);
      if (!operatorId) return json({ error: "Vehicle not found." }, 404);
      if (!(await store.authorize(userId, operatorId))) return json({ error: "You are not authorized to manage vehicles for this operator." }, 403);
      if (request.method === "PATCH") {
        const vehicle = await store.update(vehicleId, fields!);
        return vehicle ? json({ vehicle }) : json({ error: "Vehicle not found." }, 404);
      }
      return await store.remove(vehicleId) ? json({ deleted: true }) : json({ error: "Vehicle not found." }, 404);
    } catch (error) { return databaseError(error); }
  }
  return json({ error: "Use GET, POST, PATCH, or DELETE." }, 405);
}

async function readBody(request: Request): Promise<Record<string, unknown> | null> {
  try { const value = await request.json(); return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null; }
  catch { return null; }
}

