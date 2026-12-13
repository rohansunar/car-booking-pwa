import type {
  AdminRecordResource,
  AdminRecordsPage,
  BookingRecordFilters,
  PlatformAdminDashboard,
  PlatformAdminDashboardStore,
} from './types.ts'

export class PlatformAdminDashboardService implements PlatformAdminDashboardStore {
  constructor(private readonly db: any) {}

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
        .select('id,status,created_at,owner:profiles!operators_owner_id_fkey(full_name)')
        .order('created_at', { ascending: false })
        .limit(8),
      this.db
        .from('vehicles')
        .select(
          'id,plate_no,status,seat_count,operator:operators!inner(id,owner:profiles!operators_owner_id_fkey(full_name))',
        )
        .order('plate_no')
        .limit(8),
      this.db
        .from('bookings')
        .select(
          'id,status,payment_status,total_amount,service_date,created_at,operator:operators!bookings_operator_id_fkey!inner(id,owner:profiles!operators_owner_id_fkey(full_name)),customer:customers!bookings_customer_id_fkey!inner(name)',
        )
        .order('created_at', { ascending: false })
        .limit(8),
    ])

    for (const result of [operatorCount, vehicleCount, bookingCount, operators, vehicles, bookings]) {
      if (result.error) throw result.error
    }

    return {
      metrics: {
        operators: operatorCount.count ?? 0,
        vehicles: vehicleCount.count ?? 0,
        bookings: bookingCount.count ?? 0,
      },
      operators: (operators.data ?? []).map((operator: any) => ({
        id: operator.id,
        name: operator.owner?.full_name ?? '',
        status: operator.status,
        created_at: operator.created_at,
      })),
      vehicles: (vehicles.data ?? []).map((vehicle: any) => ({
        ...vehicle,
        operator: {
          id: vehicle.operator.id,
          name: vehicle.operator.owner?.full_name ?? '',
        },
      })),
      bookings: (bookings.data ?? []).map((booking: any) => ({
        ...booking,
        operator: {
          id: booking.operator.id,
          name: booking.operator.owner?.full_name ?? '',
        },
      })),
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
          .select('id,owner_id,upi_id,status,created_at,owner:profiles!operators_owner_id_fkey(full_name,phone)', {
            count: 'exact',
          })
          .order('created_at', { ascending: false })
          .range(from, to),
      vehicles: () =>
        this.db
          .from('vehicles')
          .select(
            'id,operator_id,plate_no,status,seat_count,vehicle_layout_id,operator:operators!inner(id,owner:profiles!operators_owner_id_fkey(full_name))',
            { count: 'exact' },
          )
          .order('plate_no')
          .range(from, to),
      bookings: () =>
        this.db
          .from('bookings')
          .select(
            '*,customer:customers!bookings_customer_id_fkey(name,email,phone),operator:operators!bookings_operator_id_fkey(id,owner:profiles!operators_owner_id_fkey(full_name)),trip:trips!bookings_trip_id_fkey(departs_at,arrives_at,vehicle:vehicles!trips_vehicle_id_fkey(plate_no)),start_stop:trip_stops!bookings_trip_id_start_stop_id_fkey(departs_time,arrives_time,location:locations!trip_stops_location_id_fkey(name,city)),end_stop:trip_stops!bookings_trip_id_end_stop_id_fkey(location:locations!trip_stops_location_id_fkey(name,city)),pickup_point:location_points!bookings_pickup_point_id_fkey(name,address,landmark),dropoff_point:location_points!bookings_dropoff_point_id_fkey(name,address,landmark),booker:profiles!bookings_booked_by_fkey(full_name),agent:agents!bookings_agent_id_fkey(profile:profiles!agents_user_id_fkey(full_name)),seats:booking_seats!booking_seats_booking_id_trip_id_fkey(seat_code)',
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
    let records = data ?? []
    if (resource === 'operators') {
      records = records.map((row: any) => ({
        ...row,
        display_name: row.owner?.full_name ?? null,
        phone: row.owner?.phone ?? null,
      }))
    } else if (resource === 'vehicles') {
      records = records.map((row: any) => ({
        ...row,
        operator_name: row.operator?.owner?.full_name ?? null,
      }))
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
