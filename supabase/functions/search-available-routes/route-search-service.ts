import { findRouteCandidates } from "./route-candidates.ts";
import { buildRouteResults, loadRouteInventory } from "./route-inventory.ts";
import type { SearchInput, RouteResult } from "./types.ts";

export function normalizeSearchInput(input: SearchInput) {
  return {
    from: typeof input.from === "string" ? input.from.trim() : "",
    to: typeof input.to === "string" ? input.to.trim() : "",
    travelDate: typeof input.travelDate === "string" ? input.travelDate : "",
    minSeats: input.minSeats === undefined ? 1 : Number(input.minSeats),
    timeZone: typeof input.timeZone === "string" && input.timeZone.trim()
      ? input.timeZone.trim() : "Asia/Kolkata",
  };
}

export class RouteSearchService {
  constructor(private readonly db: any) {}

  async search(input: SearchInput): Promise<RouteResult[]> {
    const search = normalizeSearchInput(input);
    const candidates = await findRouteCandidates(this.db, search.from, search.to, search.travelDate, search.timeZone);
    if (candidates.length === 0) return [];
    const inventory = await loadRouteInventory(this.db, candidates);
    return buildRouteResults(candidates, inventory, search.minSeats);
  }
}
