import type { BookingWriter, CreateBookingInput } from "./types.ts";

export class BookingService implements BookingWriter {
  constructor(private readonly db: any) {}

  async create(input: CreateBookingInput): Promise<{
    id: string;
    status: string;
    payment_status: string;
    total_amount: number;
  }> {
    // The database RPC validates fares and reserves every segment atomically.
    const { data, error } = await this.db.rpc("book_guest_seats", {
      p_trip: input.trip_id,
      p_from_stop: input.pickup_stop_id,
      p_to_stop: input.dropoff_stop_id,
      p_seats: input.seat_codes,
      p_customer_name: input.customer_name,
      p_customer_phone: input.customer_phone,
      p_customer_email: input.customer_email,
      p_service_date: input.travel_date,
    });
    if (error) throw error;
    const { data: booking, error: bookingError } = await this.db
      .from("bookings")
      .select("id,status,payment_status,total_amount")
      .eq("id", data)
      .single();
    if (bookingError) throw bookingError;
    return { ...booking, total_amount: Number(booking.total_amount) };
  }
}
