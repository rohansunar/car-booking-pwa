import { bookingContacts, type BookingContact } from '../_shared/booking-contacts.ts'
import type { BookingFilters, BookingPage, OperatorVehicleBookingStore } from './types.ts'

const BOOKING_COLUMNS =
  'id,booking_number,trip_id,operator_id,start_stop_id,end_stop_id,pickup_point_id,dropoff_point_id,service_date,booked_by,agent_id,channel,status,total_amount,payment_status,upi_transaction_id,expires_at,created_at,trip:trips!inner(id,vehicle_id,time_zone,created_at,updated_at)'
const BOOKING_SEAT_COLUMNS = 'booking_id,seat_code,segment_no,active'

type BookingRow = Record<string, any> & { trip: Record<string, unknown> }

/**
 * Operators see only bookings whose payment is awaiting review or was verified.
 * Rejected and unpaid bookings are never listed.
 */
function applyBookingFilters(query: any, filters: BookingFilters) {
  switch (filters.state) {
    case 'review':
      query = query.eq('payment_status', 'submitted')
      break
    case 'confirmed':
      query = query.eq('payment_status', 'verified').eq('status', 'confirmed')
      break
    case 'cancelled':
      query = query.eq('payment_status', 'verified').eq('status', 'cancelled')
      break
    default:
      query = query.in('payment_status', ['submitted', 'verified'])
  }
  if (filters.from) query = query.gte('service_date', filters.from)
  if (filters.to) query = query.lte('service_date', filters.to)
  return query
}

const customerOf = ({ name, phone, email }: BookingContact) => ({ name, phone, email })

export class OperatorVehicleBookingService implements OperatorVehicleBookingStore {
  constructor(private readonly db: any) {}

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token)
    return error || !data.user ? null : data.user.id
  }

  async getVehicleOperatorId(vehicleId: string): Promise<string | null> {
    const { data, error } = await this.db.from('vehicles').select('operator_id').eq('id', vehicleId).maybeSingle()
    if (error) throw error
    return data?.operator_id ?? null
  }

  async authorize(userId: string, operatorId: string): Promise<boolean> {
    return this.authorizePermission(userId, operatorId, 'bookings.view')
  }

  async authorizePaymentReview(userId: string, operatorId: string): Promise<boolean> {
    return this.authorizePermission(userId, operatorId, 'bookings.payment_review')
  }

  private async authorizePermission(userId: string, operatorId: string, permissionKey: string): Promise<boolean> {
    const { data: member, error: memberError } = await this.db
      .from('operator_members')
      .select('role_id')
      .eq('user_id', userId)
      .eq('operator_id', operatorId)
      .eq('status', 'active')
      .maybeSingle()
    if (memberError || !member) return false
    const { data, error } = await this.db
      .from('role_permissions')
      .select('permission_key')
      .eq('role_id', member.role_id)
      .eq('permission_key', permissionKey)
      .maybeSingle()
    return !error && Boolean(data)
  }

  async reviewPayment(
    vehicleId: string,
    operatorId: string,
    bookingId: string,
    actorId: string,
    decision: 'confirm' | 'reject',
    reason: string | null,
  ): Promise<'verified' | 'rejected' | null> {
    const { data, error } = await this.db.rpc('review_booking_payment', {
      p_vehicle: vehicleId,
      p_booking: bookingId,
      p_operator: operatorId,
      p_actor: actorId,
      p_decision: decision,
      p_reason: reason,
    })
    if (error) throw error
    return data === 'verified' || data === 'rejected' ? data : null
  }

  async list(
    vehicleId: string,
    operatorId: string,
    limit: number,
    offset: number,
    filters: BookingFilters,
  ): Promise<BookingPage> {
    const query = this.db
      .from('bookings')
      .select(BOOKING_COLUMNS, { count: 'exact' })
      .eq('operator_id', operatorId)
      .eq('trip.vehicle_id', vehicleId)
    const { data, error, count } = await applyBookingFilters(query, filters)
      .order('created_at', { ascending: false })
      .range(offset, offset + limit - 1)
    if (error) throw error
    return { bookings: await this.enrich(data ?? []), total: count ?? 0 }
  }

  async get(vehicleId: string, operatorId: string, bookingId: string): Promise<unknown | null> {
    const query = this.db
      .from('bookings')
      .select(BOOKING_COLUMNS)
      .eq('id', bookingId)
      .eq('operator_id', operatorId)
      .eq('trip.vehicle_id', vehicleId)
    const { data, error } = await applyBookingFilters(query, {}).maybeSingle()
    if (error) throw error
    if (!data) return null
    const [booking] = await this.enrich([data])
    return booking ?? null
  }

  private async enrich(rows: BookingRow[]): Promise<unknown[]> {
    if (!rows.length) return []
    const stopIds = [...new Set(rows.flatMap((row) => [row.start_stop_id, row.end_stop_id]))]
    const bookingIds = rows.map((row) => row.id)
    const pointIds = [...new Set(rows.flatMap((row) => [row.pickup_point_id, row.dropoff_point_id].filter(Boolean)))]
    const [contacts, stopsResult, seatsResult, pointsResult] = await Promise.all([
      bookingContacts(this.db, bookingIds),
      this.db
        .from('trip_stops')
        .select('id,location_id,stop_order,arrives_at,departs_at,arrives_time,departs_time')
        .in('id', stopIds),
      this.db.from('booking_seats').select(BOOKING_SEAT_COLUMNS).in('booking_id', bookingIds).order('segment_no'),
      pointIds.length
        ? this.db.from('location_points').select('id,name').in('id', pointIds)
        : Promise.resolve({ data: [], error: null }),
    ])
    if (stopsResult.error) throw stopsResult.error
    if (seatsResult.error) throw seatsResult.error
    if (pointsResult.error) throw pointsResult.error

    const locationIds = [...new Set((stopsResult.data ?? []).map((stop: { location_id: string }) => stop.location_id))]
    const { data: locations, error: locationsError } = locationIds.length
      ? await this.db.from('locations').select('id,name').in('id', locationIds)
      : { data: [], error: null }
    if (locationsError) throw locationsError

    const locationsById = new Map<string, Record<string, any>>()
    for (const location of locations ?? []) locationsById.set(location.id, location)
    const pointsById = new Map<string, Record<string, any>>()
    for (const point of pointsResult.data ?? []) pointsById.set(point.id, point)
    const stopsById = new Map<string, Record<string, any>>()
    for (const stop of stopsResult.data ?? []) {
      stopsById.set(stop.id, {
        id: stop.id,
        stop_order: stop.stop_order,
        arrives_at: stop.arrives_at,
        departs_at: stop.departs_at,
        arrives_time: stop.arrives_time,
        departs_time: stop.departs_time,
        location: locationsById.get(stop.location_id) ?? null,
      })
    }
    const seatsByBooking = new Map<string, Array<{ seat_code: string; segment_no: number; active: boolean }>>()
    // A booked seat has one row for each segment it covers.
    for (const seat of seatsResult.data ?? []) {
      const seats = seatsByBooking.get(seat.booking_id) ?? []
      seats.push({
        seat_code: seat.seat_code,
        segment_no: seat.segment_no,
        active: seat.active,
      })
      seatsByBooking.set(seat.booking_id, seats)
    }

    return rows.map((row) => ({
      id: row.id,
      booking_number: row.booking_number,
      trip_id: row.trip_id,
      operator_id: row.operator_id,
      service_date: row.service_date,
      booked_by: row.booked_by,
      agent_id: row.agent_id,
      pickup_point_id: row.pickup_point_id,
      dropoff_point_id: row.dropoff_point_id,
      channel: row.channel,
      status: row.status,
      total_amount: row.total_amount,
      payment_status: row.payment_status,
      upi_transaction_id: row.upi_transaction_id,
      expires_at: row.expires_at,
      created_at: row.created_at,
      trip: row.trip,
      customer: contacts.get(row.id)?.name ? customerOf(contacts.get(row.id)!) : null,
      pickup: stopsById.get(row.start_stop_id) ?? null,
      dropoff: stopsById.get(row.end_stop_id) ?? null,
      pickup_point: pointsById.get(row.pickup_point_id) ?? null,
      dropoff_point: pointsById.get(row.dropoff_point_id) ?? null,
      seats: seatsByBooking.get(row.id) ?? [],
    }))
  }
}
