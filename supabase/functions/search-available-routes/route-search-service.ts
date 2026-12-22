import { vehicleImageUrl } from "../_shared/vehicle-images.ts";
import type { RouteResult, SearchInput } from "./types.ts";

// The RPC returns a nullable image path and numeric fares; the API contract
// always provides a non-null image path and numeric-or-null fares.
type RawRouteRow = Omit<RouteResult, "vehicle_image_url" | "min_fare" | "max_fare"> & {
  vehicle_image_path: string | null;
  min_fare: number | string | null;
  max_fare: number | string | null;
};

// Postgres numeric may arrive as a string; NaN must never reach the response.
function toFare(value: number | string | null | undefined): number | null {
  if (value === null || value === undefined) return null;
  const fare = Number(value);
  return Number.isFinite(fare) ? fare : null;
}

function normalizeRoute(
  db: any,
  { vehicle_image_path, min_fare, max_fare, ...route }: RawRouteRow,
): RouteResult {
  return {
    ...route,
    vehicle_image_url: vehicleImageUrl(db, vehicle_image_path),
    min_fare: toFare(min_fare),
    max_fare: toFare(max_fare),
  };
}

export class RouteSearchService {
  constructor(private readonly db: any) {}

  async search(input: SearchInput): Promise<RouteResult[]> {
    const { data, error } = await this.db.rpc("search_available_routes", {
      p_from: input.from,
      p_to: input.to,
      p_travel_date: input.travelDate,
      p_min_seats: input.minSeats,
      p_time_zone: input.timeZone ?? "Asia/Kolkata",
    });
    if (error) throw error;
    return ((data ?? []) as RawRouteRow[]).map((row) => normalizeRoute(this.db, row));
  }
}
