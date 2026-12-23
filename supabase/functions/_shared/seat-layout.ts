// Seat maps: a layout is rows of cells. "seat" cells are bookable, "driver" cells
// are shown but not bookable, and "space" cells are empty gaps. See
// schemas/tables/12a_seat_maps.sql for the stored format.

export type SeatCell =
  | { type: "seat"; code: string; position: SeatPosition; facing: SeatFacing }
  | { type: "driver"; facing: SeatFacing }
  | { type: "space" };

export type SeatPosition = "window" | "middle" | "aisle" | "none";
export type SeatFacing = "forward" | "backward" | "left" | "right";
export type SeatMap = { rows: SeatCell[][] };

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function seatCellsOf(seatMap: unknown): Record<string, unknown>[] {
  if (!isRecord(seatMap) || !Array.isArray(seatMap.rows)) return [];
  return seatMap.rows
    .filter(Array.isArray)
    .flatMap((row) => row)
    .filter(isRecord);
}

/** Codes of every bookable seat, in natural order. Drivers and gaps are excluded. */
export function passengerSeatCodes(seatMap: unknown): string[] {
  const codes = seatCellsOf(seatMap)
    .filter((cell) => cell.type === "seat" && typeof cell.code === "string")
    .map((cell) => cell.code as string);
  return [...new Set(codes)].sort((left, right) =>
    left.localeCompare(right, undefined, { numeric: true }),
  );
}

/**
 * Rows of seat codes in the older shape the web app still reads: "D" marks the
 * driver and gaps are dropped. Remove once the web app renders seat maps directly.
 */
export function legacySeatRows(seatMap: unknown): string[][] {
  if (!isRecord(seatMap) || !Array.isArray(seatMap.rows)) return [];
  return seatMap.rows.filter(Array.isArray).map((row) =>
    row
      .filter(isRecord)
      .flatMap((cell): string[] => {
        if (cell.type === "seat" && typeof cell.code === "string") return [cell.code];
        if (cell.type === "driver") return ["D"];
        return [];
      }),
  );
}

/** PostgREST embed that reads a vehicle's capacity from its layout. */
export const LAYOUT_SEAT_COUNT_EMBED =
  "layout:vehicle_layouts!vehicles_vehicle_layout_id_fkey(seat_count)";

/** Replaces the embedded layout with the vehicle's seat_count, the shape clients already read. */
export function withSeatCount<T extends { layout?: { seat_count: number } | null }>(
  row: T,
): Omit<T, "layout"> & { seat_count: number | null } {
  const { layout, ...rest } = row;
  return { ...rest, seat_count: layout?.seat_count ?? null };
}
