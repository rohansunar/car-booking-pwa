export type TripRow = {
  id: string;
  operator_id: string;
  vehicle_id: string;
  origin: string;
  destination: string;
  departs_at: string;
  arrives_at: string;
  status: string;
};

export type StopRow = {
  id: string;
  trip_id: string;
  location_id: string;
  stop_order: number;
  arrives_at: string | null;
  departs_at: string | null;
};

export type LocationRow = { id: string; name: string; city: string };

export type VehicleRow = { id: string; plate_no: string; seat_count: number };
export type OperatorRow = { id: string; name: string };

export type LayoutRow = { seat_count: number; seat_rows: unknown };

export type SegmentRow = { trip_id: string; segment_no: number };

export type FareRow = { trip_id: string; segment_no: number; seat_code: string; price: number | string };

export type ReservationRow = { trip_id: string; segment_no: number; seat_code: string; active: boolean };

export type SearchInput = {
  from?: unknown;
  to?: unknown;
  travelDate?: unknown;
  minSeats?: unknown;
  timeZone?: unknown;
};

export type RouteCandidate = {
  trip: TripRow;
  pickup: StopRow;
  dropoff: StopRow;
  pickupAt: string;
};

export type RouteInventory = {
  operatorsById: Map<string, OperatorRow>;
  vehiclesById: Map<string, VehicleRow>;
  layoutsByCapacity: Map<number, LayoutRow>;
  segmentsByTrip: Map<string, Set<number>>;
  faresByTrip: Map<string, Map<number, Map<string, number>>>;
  reservationsByTrip: Map<string, Map<number, Map<string, boolean>>>;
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
  pickup_stop_id: string;
  available_seat_count: number;
};
