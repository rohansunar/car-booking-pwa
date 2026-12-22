import { dateInTimeZone } from "../_shared/recurrence.ts";
import {
  parseFromStopOrder,
  parseServiceDate,
  parseToStopOrder,
  parseTripId,
  parseVehicleId,
} from "./request.ts";
import type { VehicleSeatLayoutReader } from "./types.ts";

const DEFAULT_TIME_ZONE = "Asia/Kolkata";

export async function handleGetVehicleSeatLayout(
  request: Request,
  reader: VehicleSeatLayoutReader,
): Promise<Response> {
  if (request.method !== "GET") {
    return Response.json(
      { error: "Use GET to retrieve a vehicle seat layout." },
      { status: 405 },
    );
  }
  const url = new URL(request.url);
  const vehicleId = parseVehicleId(url);
  const tripId = parseTripId(url);
  const fromStopOrder = parseFromStopOrder(url);
  const toStopOrder = parseToStopOrder(url);
  const serviceDate = parseServiceDate(url);
  if (
    !vehicleId ||
    !tripId ||
    !fromStopOrder ||
    !toStopOrder ||
    !serviceDate ||
    toStopOrder <= fromStopOrder
  ) {
    return Response.json(
      {
        error:
          "Provide valid vehicle_id, trip_id, travel_date, and a forward stop-order range.",
      },
      { status: 400 },
    );
  }
  if (serviceDate < dateInTimeZone(new Date().toISOString(), DEFAULT_TIME_ZONE)) {
    return Response.json(
      {
        error: "Travel date cannot be in the past.",
        details: [{ field: "travel_date", message: "Cannot be in the past." }],
      },
      { status: 400 },
    );
  }
  return getLayoutResponse(
    reader,
    vehicleId,
    tripId,
    fromStopOrder,
    toStopOrder,
    serviceDate,
  );
}

async function getLayoutResponse(
  reader: VehicleSeatLayoutReader,
  vehicleId: string,
  tripId: string,
  fromStopOrder: number,
  toStopOrder: number,
  serviceDate: string,
): Promise<Response> {
  try {
    const layout = await reader.get(
      vehicleId,
      tripId,
      fromStopOrder,
      toStopOrder,
      serviceDate,
    );
    if (!layout)
      return Response.json(
        { error: "Vehicle, trip, segment range, or seat layout not found." },
        { status: 404 },
      );
    return Response.json({ vehicle: layout });
  } catch (error) {
    console.error("get-vehicle-seats failed:", error);
    return Response.json(
      { error: "Unable to retrieve vehicle seat layout." },
      { status: 500 },
    );
  }
}
