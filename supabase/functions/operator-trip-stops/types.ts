export type TripStopFields = {
  location_id: string;
  arrives_at: string | null;
  departs_at: string | null;
  arrives_time: string | null;
  departs_time: string | null;
};

export type TripStopTrip = {
  operator_id: string;
  operating_days: number[] | null;
};

export interface OperatorTripStopStore {
  getUserId(token: string): Promise<string | null>;
  getTrip(tripId: string, vehicleId: string): Promise<TripStopTrip | null>;
  locationAlreadyOnTrip(tripId: string, locationId: string): Promise<boolean>;
  authorize(userId: string, operatorId: string): Promise<boolean>;
  list(tripId: string): Promise<unknown[]>;
  /** Replaces a stop's selected points; false when the stop is not on the trip. */
  setPoints(tripId: string, stopId: string, pointIds: string[]): Promise<boolean>;
  create(tripId: string, fields: TripStopFields): Promise<unknown>;
  update(
    tripId: string,
    stopId: string,
    fields: TripStopFields,
  ): Promise<unknown | null>;
  remove(
    tripId: string,
    stopId: string,
  ): Promise<"deleted" | "not_found" | "not_last">;
}
