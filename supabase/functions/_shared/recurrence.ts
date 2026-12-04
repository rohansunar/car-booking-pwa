export type RecurringSchedule = {
  operating_days: number[] | null;
  service_start_date: string | null;
  service_end_date: string | null;
  time_zone: string;
};

export function isOperatingOnDate(schedule: RecurringSchedule, date: string): boolean {
  if (schedule.service_start_date && date < schedule.service_start_date) return false;
  if (schedule.service_end_date && date > schedule.service_end_date) return false;
  if (schedule.operating_days === null) return true;
  const weekday = (new Date(`${date}T00:00:00Z`).getUTCDay() + 6) % 7 + 1;
  return schedule.operating_days.includes(weekday);
}

export function dateInTimeZone(value: string, timeZone: string): string {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone, year: "numeric", month: "2-digit", day: "2-digit",
  }).formatToParts(new Date(value));
  const fields = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return `${fields.year}-${fields.month}-${fields.day}`;
}

// Convert the schedule's local wall time to an ISO timestamp for this run.
export function localDateTimeToIso(date: string, time: string, timeZone: string): string {
  const [year, month, day] = date.split("-").map(Number);
  const [hour, minute, secondWithFraction = "0"] = time.split(":");
  const [second, fraction = "0"] = secondWithFraction.split(".");
  const target = Date.UTC(year, month - 1, day, Number(hour), Number(minute), Number(second), Number(`0.${fraction}`) * 1000);
  let guess = target;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const parts = new Intl.DateTimeFormat("en-US", {
      timeZone, year: "numeric", month: "2-digit", day: "2-digit",
      hour: "2-digit", minute: "2-digit", second: "2-digit", hourCycle: "h23",
    }).formatToParts(new Date(guess));
    const fields = Object.fromEntries(parts.map((part) => [part.type, part.value]));
    const displayed = Date.UTC(Number(fields.year), Number(fields.month) - 1, Number(fields.day),
      Number(fields.hour), Number(fields.minute), Number(fields.second));
    guess += target - displayed;
  }
  return new Date(guess).toISOString();
}
