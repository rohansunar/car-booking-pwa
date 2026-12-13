export type CreateBookingInput = {
  trip_id: string
  pickup_stop_id: string
  dropoff_stop_id: string
  pickup_point_id: string
  dropoff_point_id: string
  travel_date: string
  seat_codes: string[]
  customer_name: string
  customer_phone: string
  customer_email: string
}

export type BookingWriter = {
  create(input: CreateBookingInput): Promise<{
    id: string
    status: string
    payment_status: string
    total_amount: number
    pickup_point_id: string
    dropoff_point_id: string
  }>
}
