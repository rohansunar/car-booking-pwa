export type TripFareFields = {
  from_stop_order: number;
  to_stop_order: number;
  seat_code: string;
  price: number;
};

export type TripFareRoute = Pick<
  TripFareFields,
  "from_stop_order" | "to_stop_order"
> & {
  seats: Array<{ seat_code: string; price: number | null }>;
};

export type TripFareContext = {
  operator_id: string;
  stop_orders: number[];
  seat_codes: string[];
  seat_rows: unknown;
  layout: unknown;
};

export type TripFareResponse = {
  layout: unknown;
  fares: TripFareRoute[];
};

export interface OperatorTripFareStore {
  getUserId(token: string): Promise<string | null>;
  getTripContext(
    tripId: string,
    vehicleId: string,
  ): Promise<TripFareContext | null>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  list(tripId: string): Promise<TripFareFields[]>;
  create(tripId: string, fields: TripFareFields): Promise<unknown>;
  update(
    tripId: string,
    key: Omit<TripFareFields, "price">,
    price: number,
  ): Promise<unknown | null>;
  remove(tripId: string, key: Omit<TripFareFields, "price">): Promise<boolean>;
}
