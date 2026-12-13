export type VehicleRow = {
  id: string
  plate_no: string
  seat_count: number
}

export type SeatLayoutRow = {
  seat_count: number
  seat_rows: unknown
}

export type TripRow = {
  id: string
  vehicle_id: string
  departs_at: string | null
  operating_days: number[] | null
  time_zone: string
}

export type TripStopRow = {
  stop_order: number
  location_id: string
}

export type LocationPointOption = {
  id: string
  point_type: 'pickup' | 'dropoff' | 'both'
  name: string
  address: string | null
  landmark: string | null
  instructions: string | null
  latitude: number | null
  longitude: number | null
}

export type BookingSeatRow = {
  seat_code: string
}

export type FareRow = {
  seat_code: string
  price: number | string
}

export type SeatStatus = {
  seat_code: string
  booked: boolean
  total_price: number | null
}

export type VehicleSeatLayout = {
  trip_id: string
  vehicle_id: string
  plate_no: string
  seat_count: number
  seat_rows: unknown
  from_stop_order: number
  to_stop_order: number
  seats: SeatStatus[]
  pickup_points: LocationPointOption[]
  dropoff_points: LocationPointOption[]
}

export type VehicleSeatLayoutReader = {
  get(
    vehicleId: string,
    tripId: string,
    fromStopOrder: number,
    toStopOrder: number,
    serviceDate: string,
  ): Promise<VehicleSeatLayout | null>
}
