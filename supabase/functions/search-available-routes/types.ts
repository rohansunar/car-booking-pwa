export type SearchInput = {
  from: string;
  to: string;
  travelDate: string;
  minSeats: number;
  timeZone?: string;
};

export type RouteResult = {
  trip_id: string;
  operator_id: string;
  operator_name: string;
  vehicle_id: string;
  vehicle_name: string;
  plate_no: string;
  trip_origin: string;
  trip_destination: string;
  trip_departs_at: string;
  trip_arrives_at: string;
  from_stop_order: number;
  to_stop_order: number;
  travel_date: string;
  travel_time_minutes: number;
  available_seat_count: number;
};
