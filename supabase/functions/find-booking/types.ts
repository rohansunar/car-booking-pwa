export type FindBookingResult = {
  id: string;
  booking_number: string;
  status: string;
  payment_status: string;
  total_amount: number;
  service_date: string;
  trip: {
    trip_id: string;
    origin: string;
    destination: string;
    departs_at: string | null;
    arrives_at: string | null;
    duration_minutes: number | null;
    /** Public contact details for the operator, so the customer can reach them. */
    operator: { name: string | null; phone: string | null; email: string | null };
    vehicle: { name: string; plate_no: string };
  };
  seats: { count: number; codes: string[] };
  pickup_point: { id: string; name: string } | null;
  dropoff_point: { id: string; name: string } | null;
  payment: { transaction_id: string | null };
};

export interface FindBookingReader {
  find(reference: string): Promise<FindBookingResult | null>;
}
