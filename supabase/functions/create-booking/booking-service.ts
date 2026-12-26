import type { BookingWriter, CreateBookingInput } from './types.ts'

export class BookingService implements BookingWriter {
  constructor(private readonly db: any) {}

  async create(input: CreateBookingInput): Promise<{
    id: string
    status: string
    payment_status: string
    total_amount: number
    pickup_point_id: string
    dropoff_point_id: string
  }> {
    const customerId = await this.registerCustomer(input)
    // The database RPC validates fares and reserves every segment atomically.
    const { data, error } = await this.db.rpc('book_guest_seats_with_points', {
      p_trip: input.trip_id,
      p_from_stop: input.pickup_stop_id,
      p_to_stop: input.dropoff_stop_id,
      p_seats: input.seat_codes,
      p_pickup_point_id: input.pickup_point_id,
      p_dropoff_point_id: input.dropoff_point_id,
      p_customer_id: customerId,
      p_service_date: input.travel_date,
    })
    if (error) throw error
    const { data: booking, error: bookingError } = await this.db
      .from('bookings')
      .select('id,status,payment_status,total_amount,pickup_point_id,dropoff_point_id')
      .eq('id', data)
      .single()
    if (bookingError) throw bookingError
    return { ...booking, total_amount: Number(booking.total_amount) }
  }

  // The booking stores only the account id, so the account has to exist first.
  private async registerCustomer(input: CreateBookingInput): Promise<string> {
    const userId = await this.findOrCreateCustomer(input)
    const { error } = await this.db.rpc('register_customer', { p_user: userId, p_phone: input.customer_phone })
    if (error) throw error
    return userId
  }

  private async findOrCreateCustomer(input: CreateBookingInput): Promise<string> {
    const find = async (): Promise<string | null> => {
      const { data, error } = await this.db.rpc('find_user_id_by_email', { p_email: input.customer_email })
      if (error) throw error
      return data
    }
    const existing = await find()
    if (existing) return existing

    // The email stays unconfirmed: whoever logs in later has to prove they own it.
    const { data, error } = await this.db.auth.admin.createUser({
      email: input.customer_email,
      email_confirm: false,
      user_metadata: {
        account_type: 'customer',
        full_name: input.customer_name,
      },
    })
    if (!error) return data.user.id
    // Another booking with the same email may have created it in the meantime.
    const created = await find()
    if (created) return created
    throw error
  }
}
