-- The route search RPC and its security-invoker view read these tables as service_role.
grant select on
  public.trips,
  public.operators,
  public.vehicles,
  public.trip_stops,
  public.locations,
  public.trip_segments,
  public.vehicle_layouts,
  public.booking_seats
to service_role;
