import { legacySeatRows, passengerSeatCodes } from '../_shared/seat-layout.ts'
import { dateInTimeZone, isOperatingOnDate } from '../_shared/recurrence.ts'
import { VEHICLE_LAYOUT_IMAGE_BUCKET, vehicleImageUrl } from '../_shared/vehicle-images.ts'
import type {
  BookingSeatRow,
  FareRow,
  LocationPointOption,
  SeatLayoutRow,
  SeatStatus,
  TripRow,
  TripStopRow,
  VehicleRow,
  VehicleSeatLayout,
  VehicleSeatLayoutReader,
} from './types.ts'


async function findVehicle(db: any, vehicleId: string): Promise<VehicleRow | null> {
  const { data, error } = await db.from('vehicles').select('id,plate_no,vehicle_layout_id').eq('id', vehicleId).maybeSingle()
  if (error) throw error
  return data
}

async function findTrip(db: any, vehicleId: string, tripId: string): Promise<TripRow | null> {
  const { data, error } = await db
    .from('trips')
    .select('id,vehicle_id,operating_days,time_zone')
    .eq('id', tripId)
    .eq('vehicle_id', vehicleId)
    .maybeSingle()
  if (error) throw error
  return data
}

async function findOneTimeTripDate(db: any, tripId: string, timeZone: string): Promise<string | null> {
  const { data, error } = await db
    .from('trip_stops')
    .select('arrives_at,departs_at')
    .eq('trip_id', tripId)
    .order('stop_order')
    .limit(1)
    .maybeSingle()
  if (error) throw error
  const departure = data?.departs_at ?? data?.arrives_at
  return departure ? dateInTimeZone(departure, timeZone) : null
}

async function findSeatLayout(db: any, layoutId: string): Promise<SeatLayoutRow | null> {
  const { data, error } = await db
    .from('vehicle_layouts')
    .select('name,seat_count,seat_map,vehicle_image_path,seat_layout_image_path')
    .eq('id', layoutId)
    .maybeSingle()
  if (error) throw error
  return data
}

async function loadTripRangeRows(db: any, tripId: string, from: number, to: number, serviceDate: string) {
  const stopsQuery = db
    .from('trip_stops')
    .select('id,stop_order,location_id,location:locations!trip_stops_location_id_fkey(name)')
    .eq('trip_id', tripId)
    .gte('stop_order', from)
    .lte('stop_order', to)
  // Active rows reserve the seat on each segment they cover.
  const bookingsQuery = db
    .from('booking_seats')
    .select('seat_code')
    .eq('trip_id', tripId)
    .eq('service_date', serviceDate)
    .gte('segment_no', from)
    .lt('segment_no', to)
    .eq('active', true)
  // Fare lookup uses the exact stop pair, not component-leg totals.
  const faresQuery = db
    .from('trip_seat_fares')
    .select('seat_code,price')
    .eq('trip_id', tripId)
    .eq('from_stop_order', from)
    .eq('to_stop_order', to)
  const [stopsResult, bookingsResult, faresResult] = await Promise.all([stopsQuery, bookingsQuery, faresQuery])
  if (stopsResult.error) throw stopsResult.error
  if (bookingsResult.error) throw bookingsResult.error
  if (faresResult.error) throw faresResult.error
  return {
    stops: stopsResult.data as TripStopRow[],
    bookings: bookingsResult.data as BookingSeatRow[],
    fares: faresResult.data as FareRow[],
  }
}

async function loadLocationPoints(
  db: any,
  fromLocationId: string,
  toLocationId: string,
): Promise<{ pickup: LocationPointOption[]; dropoff: LocationPointOption[] }> {
  const { data, error } = await db
    .from('location_points')
    .select('id,location_id,point_type,name')
    .in('location_id', [...new Set([fromLocationId, toLocationId])])
    .eq('is_active', true)
    .order('display_order')
    .order('name')
  if (error) throw error

  const point = (row: any): LocationPointOption => ({
    id: row.id,
    point_type: row.point_type,
    name: row.name,
  })
  const rows = data ?? []
  return {
    pickup: rows
      .filter((row: any) => row.location_id === fromLocationId && ['pickup', 'both'].includes(row.point_type))
      .map(point),
    dropoff: rows
      .filter((row: any) => row.location_id === toLocationId && ['dropoff', 'both'].includes(row.point_type))
      .map(point),
  }
}

function indexSeatFares(fares: FareRow[]): Map<string, number> {
  return new Map(fares.map((fare) => [fare.seat_code, Number(fare.price)]))
}

// Any active booking in the selected range makes that seat unavailable.
export function buildConsolidatedSeatStatuses(
  seatMap: unknown,
  bookings: BookingSeatRow[],
  fares: FareRow[],
): SeatStatus[] {
  const bookedSeats = new Set(bookings.map((booking) => booking.seat_code))
  const faresBySeat = indexSeatFares(fares)
  return passengerSeatCodes(seatMap).map((seatCode) => ({
    seat_code: seatCode,
    booked: bookedSeats.has(seatCode),
    total_price: faresBySeat.get(seatCode) ?? null,
  }))
}

function isCompleteStopRange(stops: TripStopRow[], from: number, to: number): boolean {
  return stops.length === to - from + 1
}

function createVehicleSeatLayout(
  vehicle: VehicleRow,
  tripId: string,
  origin: TripStopRow,
  destination: TripStopRow,
  layout: SeatLayoutRow,
  bookings: BookingSeatRow[],
  fares: FareRow[],
  pickupPoints: LocationPointOption[],
  dropoffPoints: LocationPointOption[],
  imageUrls: { vehicle: string | null; seat: string | null },
): VehicleSeatLayout {
  return {
    trip_id: tripId,
    vehicle_id: vehicle.id,
    vehicle_name: layout.name,
    plate_no: vehicle.plate_no,
    seat_count: layout.seat_count,
    seat_rows: legacySeatRows(layout.seat_map),
    seat_map: layout.seat_map,
    vehicle_image_url: imageUrls.vehicle,
    seat_layout_image_url: imageUrls.seat,
    from_stop_id: origin.id,
    to_stop_id: destination.id,
    origin_name: origin.location.name,
    destination_name: destination.location.name,
    seats: buildConsolidatedSeatStatuses(layout.seat_map, bookings, fares),
    pickup_points: pickupPoints,
    dropoff_points: dropoffPoints,
  }
}

export class VehicleSeatService implements VehicleSeatLayoutReader {
  constructor(private readonly db: any) {}

  async get(
    vehicleId: string,
    tripId: string,
    from: number,
    to: number,
    serviceDate: string,
  ): Promise<VehicleSeatLayout | null> {
    const [vehicle, trip] = await Promise.all([findVehicle(this.db, vehicleId), findTrip(this.db, vehicleId, tripId)])
    if (!vehicle || !trip) return null
    if (trip.operating_days === null) {
      if (await findOneTimeTripDate(this.db, tripId, trip.time_zone) !== serviceDate) return null
    } else if (!isOperatingOnDate(trip, serviceDate)) return null
    const layout = await findSeatLayout(this.db, vehicle.vehicle_layout_id)
    if (!layout) return null
    const { stops, bookings, fares } = await loadTripRangeRows(this.db, tripId, from, to, serviceDate)
    if (!isCompleteStopRange(stops, from, to)) return null
    const origin = stops.find((stop) => stop.stop_order === from)
    const destination = stops.find((stop) => stop.stop_order === to)
    if (!origin || !destination) return null
    const points = await loadLocationPoints(this.db, origin.location_id, destination.location_id)
    const storage = this.db.storage.from(VEHICLE_LAYOUT_IMAGE_BUCKET)
    const imageUrls = {
      vehicle: vehicleImageUrl(this.db, layout.vehicle_image_path),
      seat: layout.seat_layout_image_path
        ? storage.getPublicUrl(layout.seat_layout_image_path).data.publicUrl
        : null,
    }
    return createVehicleSeatLayout(
      vehicle,
      tripId,
      origin,
      destination,
      layout,
      bookings,
      fares,
      points.pickup,
      points.dropoff,
      imageUrls,
    )
  }
}
