export type BookingSummaryInput = {
  trip_id: string;
  pickup_stop_id: string;
  dropoff_stop_id: string;
  pickup_point_id: string;
  dropoff_point_id: string;
  travel_date: string;
  seat_codes: string[];
  customer_name: string;
  customer_phone: string;
  customer_email: string;
};

export type BookingSummary = {
  trip_id: string;
  travel_date: string;
  /** Location names of the passenger's pickup and drop-off stops. */
  origin: string;
  destination: string;
  /** When the passenger is picked up and dropped off; null if the stop has no time. */
  departs_at: string | null;
  arrives_at: string | null;
  duration_minutes: number | null;
  pickup_point: { id: string; name: string };
  dropoff_point: { id: string; name: string };
  operator: { name: string | null };
  vehicle: { name: string; plate_no: string };
  seats: { count: number; codes: string[] };
  fare_breakdown: {
    currency: "INR";
    items: { seat_code: string; amount: number }[];
    total: number;
  };
  /** How long seats stay held once the booking is created. */
  hold_minutes: number;
  customer: { name: string; phone: string; email: string };
};

export interface BookingSummaryReader {
  get(input: BookingSummaryInput): Promise<BookingSummary>;
}

/** A failure the caller can act on; the message is safe to show. */
export class SummaryError extends Error {
  constructor(
    readonly status: 400 | 404 | 409,
    message: string,
  ) {
    super(message);
  }
}
