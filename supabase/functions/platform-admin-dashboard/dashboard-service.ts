import { bookingContacts } from '../_shared/booking-contacts.ts'
import { LAYOUT_SEAT_COUNT_EMBED, withSeatCount } from '../_shared/seat-layout.ts'
import type {
  AdminRecordResource,
  AdminRecordsPage,
  BookingRecordFilters,
  PlatformAdminDashboard,
  PlatformAdminDashboardStore,
} from './types.ts'

type AccountInfo = { full_name: string | null; phone: string | null }

export class PlatformAdminDashboardService implements PlatformAdminDashboardStore {
  private readonly accounts = new Map<string, AccountInfo | null>()

  constructor(private readonly db: any) {}

  private async account(userId: string | null): Promise<AccountInfo | null> {
    if (!userId) return null
    if (this.accounts.has(userId)) return this.accounts.get(userId) ?? null
    const [name, phone] = await Promise.all([
      this.db.rpc('user_display_name', { p_user_id: userId }),
      this.db.rpc('user_phone', { p_user_id: userId }),
    ])
    if (name.error) throw name.error
    if (phone.error) throw phone.error
    const value = {
      full_name: typeof name.data === 'string' ? name.data : null,
      phone: typeof phone.data === 'string' ? phone.data : null,
    }
    this.accounts.set(userId, value)
    return value
  }

  async getUserId(token: string): Promise<string | null> {
    const { data, error } = await this.db.auth.getUser(token)
    return error || !data.user ? null : data.user.id
  }

  async isPlatformAdmin(userId: string): Promise<boolean> {
    const { data, error } = await this.db
      .from('platform_members')
      .select('user_id,role:roles!inner(scope,name)')
      .eq('user_id', userId)
      .eq('status', 'active')
      .eq('role.scope', 'platform')
      .eq('role.name', 'Super Admin')
      .maybeSingle()
    return !error && Boolean(data)
  }

  async getDashboard(): Promise<PlatformAdminDashboard> {
    const [operatorCount, vehicleCount, bookingCount, operators, vehicles, bookings] = await Promise.all([
      this.db.from('operators').select('id', { count: 'exact', head: true }),
      this.db.from('vehicles').select('id', { count: 'exact', head: true }),
      this.db.from('bookings').select('id', { count: 'exact', head: true }),
      this.db
        .from('operators')
        .select('id,owner_id,status,created_at')
        .order('created_at', { ascending: false })
        .limit(8),
      this.db
        .from('vehicles')
        .select(`id,plate_no,status,${LAYOUT_SEAT_COUNT_EMBED},operator:operators!inner(id,owner_id)`)
        .order('plate_no')
        .limit(8),
      this.db
        .from('bookings')
        .select(
          'id,status,payment_status,total_amount,service_date,created_at,operator:operators!bookings_operator_id_fkey!inner(id,owner_id)',
        )
        .order('created_at', { ascending: false })
        .limit(8),
    ])

    for (const result of [operatorCount, vehicleCount, bookingCount, operators, vehicles, bookings]) {
      if (result.error) throw result.error
    }

    const operatorRows = await Promise.all(
      (operators.data ?? []).map(async (operator: any) => ({
        id: operator.id,
        name: (await this.account(operator.owner_id))?.full_name ?? '',
        status: operator.status,
        created_at: operator.created_at,
      })),
    )
    const vehicleRows = await Promise.all(
      (vehicles.data ?? []).map(async (vehicle: any) => {
        const { operator, ...row } = withSeatCount(vehicle)
        return {
          ...row,
          operator: {
            id: operator.id,
            name: (await this.account(operator.owner_id))?.full_name ?? '',
          },
        }
      }),
    )
    const recentContacts = await bookingContacts(this.db, (bookings.data ?? []).map((booking: any) => booking.id))
    const bookingRows = await Promise.all(
      (bookings.data ?? []).map(async (booking: any) => {
        const { operator, ...row } = booking
        return {
          ...row,
          customer: { name: recentContacts.get(row.id)?.name ?? 'Guest customer' },
          operator: {
            id: operator.id,
            name: (await this.account(operator.owner_id))?.full_name ?? '',
          },
        }
      }),
    )

    return {
      metrics: {
        operators: operatorCount.count ?? 0,
        vehicles: vehicleCount.count ?? 0,
        bookings: bookingCount.count ?? 0,
      },
      operators: operatorRows,
      vehicles: vehicleRows,
      bookings: bookingRows,
    }
  }

  async listRecords(
    resource: AdminRecordResource,
    page: number,
    pageSize: number,
    filters: BookingRecordFilters = {},
  ): Promise<AdminRecordsPage> {
    const from = (page - 1) * pageSize
    const to = from + pageSize - 1
    const queries = {
      operators: () =>
        this.db
          .from('operators')
          .select('id,owner_id,upi_id,status,created_at', { count: 'exact' })
          .order('created_at', { ascending: false })
          .range(from, to),
      vehicles: () =>
        this.db
          .from('vehicles')
          .select(
            `id,operator_id,plate_no,status,vehicle_layout_id,${LAYOUT_SEAT_COUNT_EMBED},operator:operators!inner(id,owner_id)`,
            { count: 'exact' },
          )
          .order('plate_no')
          .range(from, to),
      bookings: () =>
        this.db
          .from('bookings')
          .select(
            '*,operator:operators!bookings_operator_id_fkey(id,owner_id),trip:trips!bookings_trip_id_fkey(created_at,updated_at,vehicle:vehicles!trips_vehicle_id_fkey(plate_no)),start_stop:trip_stops!bookings_trip_id_start_stop_id_fkey(departs_time,arrives_time,location:locations!trip_stops_location_id_fkey(name)),end_stop:trip_stops!bookings_trip_id_end_stop_id_fkey(location:locations!trip_stops_location_id_fkey(name)),pickup_point:location_points!bookings_pickup_point_id_fkey(name),dropoff_point:location_points!bookings_dropoff_point_id_fkey(name),seats:booking_seats!booking_seats_booking_id_trip_id_fkey(seat_code)',
            { count: 'exact' },
          )
          .order('created_at', { ascending: false })
          .range(from, to),
    }
    let query = queries[resource]()
    if (resource === 'bookings') {
      if (filters.bookingNumber !== undefined) {
        query = query.eq('booking_number', filters.bookingNumber)
      }
      if (filters.createdFrom) {
        query = query.gte('created_at', filters.createdFrom)
      }
      if (filters.createdBefore) {
        query = query.lt('created_at', filters.createdBefore)
      }
      if (filters.serviceDate) {
        query = query.eq('service_date', filters.serviceDate)
      }
      if (filters.paymentStatus) {
        query = query.eq('payment_status', filters.paymentStatus)
      }
    }
    const { data, error, count } = await query
    if (error) throw error
    const rows: any[] = resource === 'vehicles' ? (data ?? []).map((row: any) => withSeatCount(row)) : (data ?? [])
    let records: unknown[] = rows
    if (resource === 'operators') {
      records = await Promise.all(
        rows.map(async (row: any) => {
          const details = await this.account(row.owner_id)
          return {
            ...row,
            display_name: details?.full_name ?? null,
            phone: details?.phone ?? null,
          }
        }),
      )
    } else if (resource === 'vehicles') {
      records = await Promise.all(
        rows.map(async (row: any) => {
          const ownerId = row.operator?.owner_id ?? null
          return {
            ...row,
            operator_name: (await this.account(ownerId))?.full_name ?? null,
          }
        }),
      )
    } else if (resource === 'bookings') {
      const contacts = await bookingContacts(this.db, rows.map((row: any) => row.id))
      records = await Promise.all(
        rows.map(async (row: any) => {
          const { operator, ...booking } = row
          const [owner, booker, agent] = await Promise.all([
            this.account(operator?.owner_id ?? null),
            this.account(booking.booked_by),
            this.account(booking.agent_id),
          ])
          return {
            ...booking,
            customer: {
              name: contacts.get(booking.id)?.name ?? 'Guest customer',
              phone: contacts.get(booking.id)?.phone ?? null,
              email: contacts.get(booking.id)?.email ?? null,
            },
            operator: {
              id: operator?.id ?? null,
              owner: { full_name: owner?.full_name ?? null },
            },
            booker: booker ? { full_name: booker.full_name } : null,
            agent: agent ? { profile: { full_name: agent.full_name } } : null,
          }
        }),
      )
    }
    const total = count ?? 0
    return {
      records,
      total,
      page,
      page_size: pageSize,
      total_pages: Math.ceil(total / pageSize),
    }
  }
}
