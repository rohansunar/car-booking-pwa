export function localDate(value: string, timeZone: string): string {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(new Date(value));
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return `${values.year}-${values.month}-${values.day}`;
}

export function locationMatches(location: { name: string; city: string }, query: string): boolean {
  const normalized = query.trim().toLocaleLowerCase();
  return location.name.toLocaleLowerCase() === normalized || location.city.toLocaleLowerCase() === normalized;
}

export function seatCodes(layout: { seat_rows: unknown } | undefined): string[] {
  if (!layout || !Array.isArray(layout.seat_rows)) return [];
  return [...new Set(
    layout.seat_rows
      .filter(Array.isArray)
      .flatMap((row) => row)
      .filter((code): code is string => typeof code === "string" && code !== "D"),
  )].sort((left, right) => left.localeCompare(right, undefined, { numeric: true }));
}
