export type VehicleRow = {
  id: string;
  plate_no: string;
  seat_count: number;
};

export type SeatLayoutRow = {
  seat_count: number;
  seat_rows: unknown;
};

export type TripRow = {
  id: string;
  vehicle_id: string;
  departs_at: string | null;
  operating_days: number[] | null;
  service_start_date: string | null;
  service_end_date: string | null;
  time_zone: string;
};

export type TripSegmentRow = {
  segment_no: number;
  from_stop_order: number;
  to_stop_order: number;
};

export type BookingSeatRow = {
  seat_code: string;
};

export type FareRow = {
  seat_code: string;
  price: number | string;
};

export type SeatStatus = {
  seat_code: string;
  booked: boolean;
  total_price: number | null;
};

export type VehicleSeatLayout = {
  trip_id: string;
  vehicle_id: string;
  plate_no: string;
  seat_count: number;
  seat_rows: unknown;
  from_stop_order: number;
  to_stop_order: number;
  seats: SeatStatus[];
};

export type VehicleSeatLayoutReader = {
  get(vehicleId: string, tripId: string, fromStopOrder: number, toStopOrder: number, serviceDate: string): Promise<VehicleSeatLayout | null>;
};
