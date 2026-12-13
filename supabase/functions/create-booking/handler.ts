import { createBookingSchema, validationDetails } from './validation.ts'
import type { BookingWriter } from './types.ts'

export async function handleCreateBooking(request: Request, writer: BookingWriter): Promise<Response> {
  if (request.method !== 'POST') {
    return Response.json({ error: 'Use POST to create a booking.' }, { status: 405 })
  }

  let body: unknown
  try {
    body = await request.json()
  } catch {
    return Response.json({ error: 'Request body must be valid JSON.' }, { status: 400 })
  }
  const parsed = createBookingSchema.safeParse(body)
  if (!parsed.success) {
    return Response.json(
      {
        error: 'Invalid booking details.',
        details: validationDetails(parsed.error.issues),
      },
      { status: 400 },
    )
  }

  try {
    const booking = await writer.create(parsed.data)
    return Response.json(
      {
        booking_id: booking.id,
        status: booking.status,
        payment_status: booking.payment_status,
        total_amount: booking.total_amount,
        pickup_point_id: booking.pickup_point_id,
        dropoff_point_id: booking.dropoff_point_id,
      },
      { status: 201 },
    )
  } catch (error) {
    console.error('create-booking failed:', error)
    const message = typeof error === 'object' && error !== null && 'message' in error ? String(error.message) : ''
    if (
      /already booked|not bookable|invalid|duplicate seats|not bookable|does not operate|service date|fare is not configured|missing one or more stops/i.test(
        message,
      )
    ) {
      return Response.json({ error: message }, { status: 409 })
    }
    return Response.json({ error: 'Unable to create booking.' }, { status: 500 })
  }
}
