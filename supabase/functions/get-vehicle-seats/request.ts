const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function parseUuidParameter(url: URL, parameter: string): string | null {
  const value = url.searchParams.get(parameter)?.trim() ?? "";
  return UUID_PATTERN.test(value) ? value : null;
}

export function parseVehicleId(url: URL): string | null {
  return parseUuidParameter(url, "vehicle_id");
}

export function parseTripId(url: URL): string | null {
  return parseUuidParameter(url, "trip_id");
}

function parsePositiveInteger(url: URL, parameter: string): number | null {
  const value = url.searchParams.get(parameter) ?? "";
  if (!/^\d+$/.test(value)) return null;
  const parsed = Number(value);
  return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : null;
}

export function parseFromStopOrder(url: URL): number | null {
  return parsePositiveInteger(url, "from_stop_order");
}

export function parseToStopOrder(url: URL): number | null {
  return parsePositiveInteger(url, "to_stop_order");
}

export function parseServiceDate(url: URL): string | null {
  const value = url.searchParams.get("travel_date") ?? "";
  const parsed = new Date(`${value}T00:00:00.000Z`);
  return /^\d{4}-\d{2}-\d{2}$/.test(value) &&
    !Number.isNaN(parsed.getTime()) &&
    parsed.toISOString().slice(0, 10) === value
    ? value
    : null;
}
