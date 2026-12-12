export function passengerSeatCodes(seatRows: unknown): string[] {
  if (!Array.isArray(seatRows)) return [];
  // Driver positions are displayed in the layout but cannot be booked.
  return [
    ...new Set(
      seatRows
        .filter(Array.isArray)
        .flatMap((row) => row)
        .filter(
          (code): code is string => typeof code === "string" && code !== "D",
        ),
    ),
  ].sort((left, right) =>
    left.localeCompare(right, undefined, { numeric: true }),
  );
}
