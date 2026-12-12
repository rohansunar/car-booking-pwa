import type {
  TripFareContext,
  TripFareFields,
  TripFareRoute,
} from "./types.ts";

// Booking requires every stop number between the selected stops to exist.
export function hasEveryStop(
  stopOrders: number[],
  from: number,
  to: number,
): boolean {
  return (
    stopOrders.filter((order) => order >= from && order <= to).length ===
    to - from + 1
  );
}

// One entry per bookable stop pair, listing every passenger seat; unset fares have a null price.
export function buildFareGrid(
  trip: TripFareContext,
  fares: TripFareFields[],
): TripFareRoute[] {
  const prices = new Map(
    fares.map((fare) => [
      `${fare.from_stop_order}:${fare.to_stop_order}:${fare.seat_code}`,
      fare.price,
    ]),
  );
  return trip.stop_orders.flatMap((from) =>
    trip.stop_orders
      .filter((to) => to > from && hasEveryStop(trip.stop_orders, from, to))
      .map((to) => ({
        from_stop_order: from,
        to_stop_order: to,
        seats: trip.seat_codes.map((seatCode) => ({
          seat_code: seatCode,
          price: prices.get(`${from}:${to}:${seatCode}`) ?? null,
        })),
      })),
  );
}
