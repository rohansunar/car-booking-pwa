export type VehicleRow = {
  id: string
  plate_no: string
  vehicle_layout_id: string
}

export type SeatLayoutRow = {
  name: string
  seat_count: number
  seat_map: unknown
  vehicle_image_path: string | null
  seat_layout_image_path: string | null
}

export type TripRow = {
  id: string
  vehicle_id: string
  operating_days: number[] | null
  time_zone: string
}

export type TripStopRow = {
  id: string
  stop_order: number
  location_id: string
  location: { name: string }
}

export type LocationPointOption = {
  id: string
  point_type: 'pickup' | 'dropoff' | 'both'
  name: string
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
  vehicle_name: string
  plate_no: string
  seat_count: number
  /** Rows of seat codes for older clients; "D" marks the driver. */
  seat_rows: string[][]
  /** Full seat map: cells with seat position and facing. */
  seat_map: unknown
  /** Public URL; the default image is used when the layout has no photo. */
  vehicle_image_url: string
  seat_layout_image_url: string | null
  from_stop_id: string
  to_stop_id: string
  origin_name: string
  destination_name: string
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
