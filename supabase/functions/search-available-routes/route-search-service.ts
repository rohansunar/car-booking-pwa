import type { RouteResult, SearchInput } from "./types.ts";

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
    return (data ?? []) as RouteResult[];
  }
}
