SET local check_function_bodies = off;

CREATE SEQUENCE "public"."booking_number_seq" AS bigint INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE;

CREATE TABLE "public"."agent_grants" (
  "id"             uuid         NOT NULL DEFAULT gen_random_uuid(),
  "agent_id"       uuid         NOT NULL,
  "operator_id"    uuid         NOT NULL,
  "vehicle_id"     uuid,
  "can_book"       boolean      NOT NULL DEFAULT true,
  "commission_pct" numeric(5,2) NOT NULL DEFAULT 0,
  CONSTRAINT "agent_grants_agent_id_operator_id_vehicle_id_key" UNIQUE NULLS NOT DISTINCT (agent_id, operator_id, vehicle_id),
  CONSTRAINT "agent_grants_commission_pct_check" CHECK (((commission_pct >= (0)::numeric) AND (commission_pct <= (100)::numeric))),
  CONSTRAINT "agent_grants_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."agent_grants"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."agents" (
  "user_id" uuid NOT NULL,
  CONSTRAINT "agents_pkey" PRIMARY KEY (user_id)
);

ALTER TABLE "public"."agents"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."audit_log" (
  "id"         bigint                   GENERATED ALWAYS AS IDENTITY NOT NULL,
  "actor_id"   uuid,
  "action"     text                     NOT NULL,
  "entity"     text,
  "entity_id"  uuid,
  "detail"     jsonb,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "audit_log_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."audit_log"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."booking_seats" (
  "id"           uuid    NOT NULL DEFAULT gen_random_uuid(),
  "booking_id"   uuid    NOT NULL,
  "trip_id"      uuid    NOT NULL,
  "service_date" date    NOT NULL,
  "seat_code"    text    NOT NULL,
  "segment_no"   integer NOT NULL,
  "active"       boolean NOT NULL DEFAULT true,
  CONSTRAINT "booking_seats_booking_id_seat_code_segment_no_key" UNIQUE (booking_id, seat_code, segment_no),
  CONSTRAINT "booking_seats_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."booking_seats"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."bookings" (
  "id"               uuid   NOT NULL DEFAULT gen_random_uuid(),
  "booking_number"   bigint NOT NULL DEFAULT nextval('public.booking_number_seq'::regclass),
  "trip_id"          uuid   NOT NULL,
  "operator_id"      uuid   NOT NULL,
  "start_stop_id"    uuid   NOT NULL,
  "end_stop_id"      uuid   NOT NULL,
  "pickup_point_id"  uuid,
  "dropoff_point_id" uuid,
  "service_date"     date   NOT NULL,
  "booked_by"        uuid,
  "customer_id"      uuid   NOT NULL,
  "agent_id"         uuid,
  CONSTRAINT "bookings_booking_number_key" UNIQUE (booking_number),
  CONSTRAINT "bookings_check" CHECK ((start_stop_id <> end_stop_id)),
  CONSTRAINT "bookings_id_trip_id_key" UNIQUE (id, trip_id),
  CONSTRAINT "bookings_id_trip_id_service_date_key" UNIQUE (id, trip_id, service_date),
  CONSTRAINT "bookings_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."bookings"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."customers" (
  "id"         uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "name"       text                     NOT NULL,
  "phone"      text,
  "email"      text,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "customers_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."customers"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."drivers" (
  "operator_id" uuid NOT NULL,
  "user_id"     uuid NOT NULL,
  "license_no"  text,
  CONSTRAINT "drivers_pkey" PRIMARY KEY (operator_id, user_id)
);

ALTER TABLE "public"."drivers"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."location_points" (
  "id"            uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "location_id"   uuid                     NOT NULL,
  "point_type"    text                     NOT NULL,
  "name"          text                     NOT NULL,
  "is_active"     boolean                  NOT NULL DEFAULT true,
  "display_order" integer                  NOT NULL DEFAULT 0,
  "created_at"    timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "location_points_location_id_point_type_name_key" UNIQUE (location_id, point_type, name),
  CONSTRAINT "location_points_name_check" CHECK ((length(TRIM(BOTH FROM name)) > 0)),
  CONSTRAINT "location_points_pkey" PRIMARY KEY (id),
  CONSTRAINT "location_points_point_type_check" CHECK ((point_type = ANY (ARRAY['pickup'::text, 'dropoff'::text, 'both'::text])))
);

ALTER TABLE "public"."location_points"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."locations" (
  "id"         uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "name"       text                     NOT NULL,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "locations_name_key" UNIQUE (name),
  CONSTRAINT "locations_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."locations"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."operator_members" (
  "operator_id" uuid NOT NULL,
  "user_id"     uuid NOT NULL,
  "role_id"     uuid NOT NULL,
  CONSTRAINT "operator_members_pkey" PRIMARY KEY (operator_id, user_id)
);

ALTER TABLE "public"."operator_members"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."operators" (
  "id"       uuid NOT NULL DEFAULT gen_random_uuid(),
  "upi_id"   text,
  "owner_id" uuid NOT NULL,
  CONSTRAINT "operators_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."operators"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."permissions" (
  "key"         text NOT NULL,
  "scope"       text NOT NULL,
  "description" text,
  CONSTRAINT "permissions_pkey" PRIMARY KEY (key),
  CONSTRAINT "permissions_scope_check" CHECK ((scope = ANY (ARRAY['platform'::text, 'operator'::text])))
);

ALTER TABLE "public"."permissions"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."platform_members" (
  "user_id" uuid NOT NULL,
  "role_id" uuid NOT NULL,
  CONSTRAINT "platform_members_pkey" PRIMARY KEY (user_id)
);

ALTER TABLE "public"."platform_members"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."profiles" (
  "id"         uuid                     NOT NULL,
  "full_name"  text,
  "avatar_url" text,
  "phone"      text,
  "created_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "profiles_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."profiles"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."role_permissions" (
  "role_id"        uuid NOT NULL,
  "permission_key" text NOT NULL,
  CONSTRAINT "role_permissions_pkey" PRIMARY KEY (role_id, permission_key)
);

ALTER TABLE "public"."role_permissions"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."roles" (
  "id"          uuid    NOT NULL DEFAULT gen_random_uuid(),
  "scope"       text    NOT NULL,
  "operator_id" uuid,
  "name"        text    NOT NULL,
  "is_system"   boolean NOT NULL DEFAULT false,
  CONSTRAINT "roles_pkey" PRIMARY KEY (id),
  CONSTRAINT "roles_scope_check" CHECK ((scope = ANY (ARRAY['platform'::text, 'operator'::text]))),
  CONSTRAINT "roles_scope_operator_id_name_key" UNIQUE NULLS NOT DISTINCT (scope, operator_id, name)
);

ALTER TABLE "public"."roles"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."trip_seat_fares" (
  "trip_id"         uuid          NOT NULL,
  "from_stop_order" integer       NOT NULL,
  "to_stop_order"   integer       NOT NULL,
  "seat_code"       text          NOT NULL,
  "price"           numeric(10,2) NOT NULL,
  CONSTRAINT "trip_seat_fares_check" CHECK ((to_stop_order > from_stop_order)),
  CONSTRAINT "trip_seat_fares_pkey" PRIMARY KEY (trip_id, from_stop_order, to_stop_order, seat_code),
  CONSTRAINT "trip_seat_fares_price_check" CHECK ((price >= (0)::numeric))
);

ALTER TABLE "public"."trip_seat_fares"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."trip_stops" (
  "id"           uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "trip_id"      uuid                     NOT NULL,
  "location_id"  uuid                     NOT NULL,
  "stop_order"   integer                  NOT NULL,
  "arrives_at"   timestamp with time zone,
  "departs_at"   timestamp with time zone,
  "arrives_time" time without time zone,
  "departs_time" time without time zone,
  CONSTRAINT "trip_stops_check" CHECK ((((arrives_at IS NOT NULL) AND (departs_at IS NOT NULL) AND (departs_at >= arrives_at)) OR ((arrives_time IS NOT NULL) OR (departs_time IS
    NOT NULL)))),
  CONSTRAINT "trip_stops_pkey" PRIMARY KEY (id),
  CONSTRAINT "trip_stops_stop_order_check" CHECK ((stop_order > 0)),
  CONSTRAINT "trip_stops_trip_id_id_key" UNIQUE (trip_id, id),
  CONSTRAINT "trip_stops_trip_id_stop_order_key" UNIQUE (trip_id, stop_order)
);

ALTER TABLE "public"."trip_stops"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."trips" (
  "id"             uuid                     NOT NULL DEFAULT gen_random_uuid(),
  "operator_id"    uuid                     NOT NULL,
  "vehicle_id"     uuid                     NOT NULL,
  "driver_user_id" uuid,
  "operating_days" smallint[],
  "time_zone"      text                     NOT NULL DEFAULT 'Asia/Kolkata'::text,
  "status"         text                     NOT NULL DEFAULT 'scheduled'::text,
  "created_at"     timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"     timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "trips_operating_days_check"
    CHECK
    (((operating_days IS NULL) OR ((cardinality(operating_days) > 0) AND (operating_days <@ ARRAY[(1)::smallint, (2)::smallint, (3)::smallint, (4)::smallint, (5)::smallint,
    (6)::smallint, (7)::smallint])))),
  CONSTRAINT "trips_pkey" PRIMARY KEY (id),
  CONSTRAINT "trips_status_check" CHECK ((status = ANY (ARRAY['draft'::text, 'scheduled'::text, 'completed'::text, 'cancelled'::text])))
);

ALTER TABLE "public"."trips"
  ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."vehicle_layouts" (
  "id"                     uuid    NOT NULL DEFAULT gen_random_uuid(),
  "name"                   text    NOT NULL,
  "seat_count"             integer NOT NULL,
  "seat_rows"              jsonb   NOT NULL,
  "vehicle_image_path"     text,
  "seat_layout_image_path" text,
  CONSTRAINT "vehicle_layouts_id_key" UNIQUE (id),
  CONSTRAINT "vehicle_layouts_id_seat_count_key" UNIQUE (id, seat_count),
  CONSTRAINT "vehicle_layouts_pkey" PRIMARY KEY (seat_count),
  CONSTRAINT "vehicle_layouts_seat_count_check" CHECK (((seat_count >= 1) AND (seat_count <= 100))),
  CONSTRAINT "vehicle_layouts_seat_rows_check" CHECK ((jsonb_typeof(seat_rows) = 'array'::text))
);

CREATE TABLE "public"."vehicles" (
  "id"          uuid NOT NULL DEFAULT gen_random_uuid(),
  "operator_id" uuid NOT NULL,
  "plate_no"    text NOT NULL,
  CONSTRAINT "vehicles_operator_id_plate_no_key" UNIQUE (operator_id, plate_no),
  CONSTRAINT "vehicles_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."vehicles"
  ENABLE ROW LEVEL SECURITY;

ALTER SEQUENCE "public"."booking_number_seq" OWNED BY "public"."bookings"."booking_number";

CREATE TYPE "public"."active_status" AS ENUM (
  'pending',
  'active',
  'disabled'
);

ALTER TABLE "public"."agent_grants"
  ADD COLUMN "status" public.active_status NOT NULL DEFAULT 'active'::public.active_status;

ALTER TABLE "public"."agents"
  ADD COLUMN "status" public.active_status NOT NULL DEFAULT 'pending'::public.active_status;

ALTER TABLE "public"."drivers"
  ADD COLUMN "status" public.active_status NOT NULL DEFAULT 'active'::public.active_status;

ALTER TABLE "public"."operator_members"
  ADD COLUMN "status" public.active_status NOT NULL DEFAULT 'active'::public.active_status;

ALTER TABLE "public"."operator_members"
  ADD COLUMN "created_at" timestamp WITH time zone NOT NULL DEFAULT now();

ALTER TABLE "public"."platform_members"
  ADD COLUMN "status" public.active_status NOT NULL DEFAULT 'active'::public.active_status;

ALTER TABLE "public"."platform_members"
  ADD COLUMN "created_at" timestamp WITH time zone NOT NULL DEFAULT now();

CREATE TYPE "public"."booking_channel" AS ENUM (
  'customer',
  'agent',
  'operator_staff'
);

ALTER TABLE "public"."bookings"
  ADD COLUMN "channel" public.booking_channel NOT NULL;

CREATE TYPE "public"."booking_status" AS ENUM (
  'pending',
  'confirmed',
  'cancelled'
);

ALTER TABLE "public"."bookings"
  ADD COLUMN "status" public.booking_status NOT NULL DEFAULT 'pending'::public.booking_status;

ALTER TABLE "public"."bookings"
  ADD COLUMN "total_amount" numeric(10,2) NOT NULL;

ALTER TABLE "public"."bookings"
  ADD COLUMN "upi_transaction_id" text;

CREATE TYPE "public"."operator_status" AS ENUM (
  'pending',
  'approved',
  'suspended'
);

ALTER TABLE "public"."operators"
  ADD COLUMN "status" public.operator_status NOT NULL DEFAULT 'pending'::public.operator_status;

ALTER TABLE "public"."operators"
  ADD COLUMN "created_at" timestamp WITH time zone NOT NULL DEFAULT now();

CREATE TYPE "public"."payment_status" AS ENUM (
  'not_submitted',
  'submitted',
  'verified',
  'rejected'
);

ALTER TABLE "public"."bookings"
  ADD COLUMN "payment_status" public.payment_status NOT NULL DEFAULT 'not_submitted'::public.payment_status;

ALTER TABLE "public"."bookings"
  ADD COLUMN "expires_at" timestamp WITH time zone;

ALTER TABLE "public"."bookings"
  ADD COLUMN "created_at" timestamp WITH time zone NOT NULL DEFAULT now();

CREATE TYPE "public"."vehicle_status" AS ENUM (
  'draft',
  'pending',
  'approved',
  'active',
  'suspended'
);

ALTER TABLE "public"."vehicles"
  ADD COLUMN "status" public.vehicle_status NOT NULL DEFAULT 'draft'::public.vehicle_status;

ALTER TABLE "public"."vehicles"
  ADD COLUMN "seat_count" integer NOT NULL;

ALTER TABLE "public"."vehicles"
  ADD COLUMN "vehicle_layout_id" uuid NOT NULL;

CREATE OR REPLACE FUNCTION public.agent_can_book (
  op  uuid,
  veh uuid
)
  RETURNS boolean
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  select exists (
    select 1 from agent_grants g join agents a on a.user_id = g.agent_id
    where g.agent_id = (select auth.uid()) and a.status = 'active'
      and g.status = 'active' and g.can_book and g.operator_id = op
      and (g.vehicle_id is null or g.vehicle_id = veh));
$function$;

REVOKE ALL ON FUNCTION "public"."agent_can_book"(uuid, uuid) FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.assert_booking_location_points (
  p_trip          uuid,
  p_from_stop     uuid,
  p_to_stop       uuid,
  p_pickup_point  uuid,
  p_dropoff_point uuid
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_from_location uuid;
  v_to_location uuid;
  v_point_location uuid;
  v_point_type text;
  v_point_active boolean;
begin
  select from_stop.location_id, to_stop.location_id
    into v_from_location, v_to_location
  from trip_stops from_stop
  join trip_stops to_stop on to_stop.trip_id = from_stop.trip_id
  where from_stop.trip_id = p_trip
    and from_stop.id = p_from_stop
    and to_stop.id = p_to_stop;
  if not found then raise exception 'invalid pickup or drop-off stop'; end if;

  select location_id, point_type, is_active
    into v_point_location, v_point_type, v_point_active
  from location_points where id = p_pickup_point;
  if not found or not v_point_active or v_point_location <> v_from_location
     or v_point_type not in ('pickup', 'both') then
    raise exception 'invalid pickup point for selected origin';
  end if;

  select location_id, point_type, is_active
    into v_point_location, v_point_type, v_point_active
  from location_points where id = p_dropoff_point;
  if not found or not v_point_active or v_point_location <> v_to_location
     or v_point_type not in ('dropoff', 'both') then
    raise exception 'invalid drop-off point for selected destination';
  end if;
end $function$;

REVOKE ALL ON FUNCTION "public"."assert_booking_location_points"(uuid, uuid, uuid, uuid, uuid) FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.assert_trip_not_duplicate (
  p_new public.trips
)
  RETURNS void
  LANGUAGE plpgsql
  SET search_path TO 'public'
  AS $function$
declare
  v_time time := trip_departure_time(p_new.id);
begin
  -- Serialize writes per vehicle so concurrent requests cannot both pass the check.
  perform 1 from vehicles where id = p_new.vehicle_id for no key update;

  if exists (
    select 1 from trips t
    where t.vehicle_id = p_new.vehicle_id and t.id <> p_new.id and t.status in ('draft', 'scheduled')
      and case
        when p_new.operating_days is null and t.operating_days is null
          then trip_departure_time(t.id) is not distinct from v_time
        when p_new.operating_days is not null and t.operating_days is not null
          then t.time_zone = p_new.time_zone and t.operating_days && p_new.operating_days
            and trip_departure_time(t.id) is not distinct from v_time
        else false
      end
  ) then
    raise exception 'duplicate trip for this vehicle' using errcode = '23505';
  end if;
end $function$;

REVOKE ALL ON FUNCTION "public"."assert_trip_not_duplicate"(public.trips) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.book_guest_seats (
  p_trip           uuid,
  p_from_stop      uuid,
  p_to_stop        uuid,
  p_seats          text[],
  p_customer_name  text,
  p_customer_phone text,
  p_customer_email text,
  p_service_date   date
)
  RETURNS uuid
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_departure_at timestamptz;
  v_stop_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_customer uuid;
  v_id uuid;
begin
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct seat_code) from unnest(p_seats) as s(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;
  if nullif(trim(p_customer_name), '') is null then raise exception 'customer name is required'; end if;
  if nullif(trim(p_customer_phone), '') is null or nullif(trim(p_customer_email), '') is null then
    raise exception 'customer phone and email are required';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' then raise exception 'trip not bookable'; end if;
  if p_service_date is null then raise exception 'service date is required'; end if;
  if v_trip.operating_days is not null then
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
  end if;
  select (p_service_date + coalesce(departs_time, arrives_time)) at time zone v_trip.time_zone
    into v_departure_at from trip_stops where trip_id = p_trip and id = p_from_stop;
  if v_departure_at is null or v_departure_at <= now() then raise exception 'trip not bookable'; end if;

  select stop_order into v_from_order from trip_stops where trip_id = p_trip and id = p_from_stop;
  if not found then raise exception 'invalid pickup stop'; end if;
  select stop_order into v_to_order from trip_stops where trip_id = p_trip and id = p_to_stop;
  if not found or v_to_order <= v_from_order then raise exception 'invalid drop-off stop'; end if;

  if exists (
    select 1 from unnest(p_seats) as selected(seat_code)
    where not exists (
      select 1 from vehicles v
      join vehicle_layouts vl on vl.seat_count = v.seat_count
      cross join lateral jsonb_array_elements(vl.seat_rows) as layout_row(row_json)
      cross join lateral jsonb_array_elements_text(layout_row.row_json) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id and layout_seat.seat_code = selected.seat_code
        and layout_seat.seat_code <> 'D'
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_stop_count from trip_stops
   where trip_id = p_trip and stop_order between v_from_order and v_to_order;
  if v_stop_count <> v_to_order - v_from_order + 1 then
    raise exception 'trip route is missing one or more stops';
  end if;
  select count(*), coalesce(sum(price), 0) into v_fare_count, v_total
  from trip_seat_fares
  where trip_id = p_trip and from_stop_order = v_from_order and to_stop_order = v_to_order
    and seat_code = any(p_seats);
  if v_fare_count <> cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and route';
  end if;

  v_customer := public.find_or_create_customer(p_customer_name, p_customer_phone, p_customer_email);

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id, service_date,
                        booked_by, customer_id, channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, p_service_date,
          null, v_customer, 'customer', 'pending', v_total, now() + interval '10 minutes')
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no)
    select v_id, p_trip, p_service_date, seat_code, segment_no
    from unnest(p_seats) as selected(seat_code)
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no);
  exception when unique_violation then
    raise exception 'one or more selected seats are already booked for part of this route';
  end;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (null, 'booking.create', 'booking', v_id,
          jsonb_build_object('channel', 'guest', 'seats', p_seats,
                             'from_stop', p_from_stop, 'to_stop', p_to_stop,
                             'total_amount', v_total));
  return v_id;
end $function$;

REVOKE ALL ON FUNCTION "public"."book_guest_seats"(uuid, uuid, uuid, text[], text, text, text, date) FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.book_guest_seats_with_points (
  p_trip             uuid,
  p_from_stop        uuid,
  p_to_stop          uuid,
  p_seats            text[],
  p_pickup_point_id  uuid,
  p_dropoff_point_id uuid,
  p_customer_name    text,
  p_customer_phone   text,
  p_customer_email   text,
  p_service_date     date
)
  RETURNS uuid
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_booking_id uuid;
begin
  perform public.assert_booking_location_points(
    p_trip, p_from_stop, p_to_stop, p_pickup_point_id, p_dropoff_point_id
  );
  v_booking_id := public.book_guest_seats(
    p_trip, p_from_stop, p_to_stop, p_seats,
    p_customer_name, p_customer_phone, p_customer_email, p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $function$;

REVOKE ALL ON FUNCTION "public"."book_guest_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, text, date) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.book_seats (
  p_trip            uuid,
  p_from_stop       uuid,
  p_to_stop         uuid,
  p_seats           text[],
  p_passenger_name  text,
  p_passenger_phone text   DEFAULT NULL::text,
  p_service_date    date   DEFAULT NULL::date
)
  RETURNS uuid
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_uid uuid := auth.uid();
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_service_date date;
  v_departure_at timestamptz;
  v_stop_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_channel booking_channel;
  v_agent uuid; v_contact_customer uuid;
  v_id uuid;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct selected.seat_code)
                                from unnest(p_seats) as selected(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' then raise exception 'trip not bookable'; end if;
  if p_service_date is null then raise exception 'service date is required'; end if;
  if v_trip.operating_days is not null then
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
  end if;
  v_service_date := p_service_date;
  select (v_service_date + coalesce(departs_time, arrives_time)) at time zone v_trip.time_zone
    into v_departure_at from trip_stops where trip_id = p_trip and id = p_from_stop;
  if v_departure_at is null or v_departure_at <= now() then raise exception 'trip not bookable'; end if;

  select stop_order into v_from_order from trip_stops
   where trip_id = p_trip and id = p_from_stop;
  if not found then raise exception 'invalid pickup stop'; end if;
  select stop_order into v_to_order from trip_stops
   where trip_id = p_trip and id = p_to_stop;
  if not found or v_to_order <= v_from_order then raise exception 'invalid drop-off stop'; end if;

  if exists (
    select 1
    from unnest(p_seats) as selected(seat_code)
    where not exists (
      select 1
      from vehicles v
      join vehicle_layouts vl on vl.seat_count = v.seat_count
      cross join lateral jsonb_array_elements(vl.seat_rows) as layout_row(row_json)
      cross join lateral jsonb_array_elements_text(layout_row.row_json) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id
        and layout_seat.seat_code = selected.seat_code
        and layout_seat.seat_code <> 'D'
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_stop_count from trip_stops
   where trip_id = p_trip and stop_order between v_from_order and v_to_order;
  if v_stop_count <> v_to_order - v_from_order + 1 then
    raise exception 'trip route is missing one or more stops';
  end if;

  select count(*), coalesce(sum(f.price), 0)
    into v_fare_count, v_total
  from trip_seat_fares f
  where f.trip_id = p_trip
    and f.from_stop_order = v_from_order and f.to_stop_order = v_to_order
    and f.seat_code = any(p_seats);
  if v_fare_count <> cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and route';
  end if;

  if has_operator_perm(v_trip.operator_id, 'bookings.create') then
    v_channel := 'operator_staff';
  elsif agent_can_book(v_trip.operator_id, v_trip.vehicle_id) then
    v_channel := 'agent'; v_agent := v_uid;
  else
    v_channel := 'customer';
  end if;

  v_contact_customer := public.find_or_create_customer(p_passenger_name, p_passenger_phone, null);

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id,
                        service_date, booked_by, customer_id, agent_id, channel,
                        status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, v_service_date,
          v_uid, v_contact_customer, v_agent, v_channel,
          case when v_channel = 'customer' then 'pending' else 'confirmed' end::booking_status,
          v_total,
          case when v_channel = 'customer' then now() + interval '10 minutes' end)
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no)
    select v_id, p_trip, v_service_date, seat_code, segment_no
    from unnest(p_seats) as selected(seat_code)
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no);
  exception when unique_violation then
    raise exception 'one or more selected seats are already booked for part of this route';
  end;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (v_uid, 'booking.create', 'booking', v_id,
          jsonb_build_object('channel', v_channel, 'seats', p_seats,
                             'from_stop', p_from_stop, 'to_stop', p_to_stop,
                             'total_amount', v_total));
  return v_id;
end $function$;

REVOKE ALL ON FUNCTION "public"."book_seats"(uuid, uuid, uuid, text[], text, text, date) FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.book_seats_with_points (
  p_trip             uuid,
  p_from_stop        uuid,
  p_to_stop          uuid,
  p_seats            text[],
  p_pickup_point_id  uuid,
  p_dropoff_point_id uuid,
  p_passenger_name   text,
  p_passenger_phone  text,
  p_service_date     date
)
  RETURNS uuid
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_booking_id uuid;
begin
  perform public.assert_booking_location_points(
    p_trip, p_from_stop, p_to_stop, p_pickup_point_id, p_dropoff_point_id
  );
  v_booking_id := public.book_seats(
    p_trip, p_from_stop, p_to_stop, p_seats,
    p_passenger_name, p_passenger_phone, p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $function$;

REVOKE ALL ON FUNCTION "public"."book_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, date) FROM PUBLIC, "anon", "service_role";

CREATE OR REPLACE FUNCTION public.custom_access_token_hook (
  event jsonb
)
  RETURNS jsonb
  LANGUAGE plpgsql
  STABLE
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  claims jsonb := event -> 'claims';
  active_operator_ids jsonb;
begin
  select coalesce(jsonb_agg(membership.operator_id::text), '[]'::jsonb)
  into active_operator_ids
  from public.operator_members as membership
  join public.roles as role_row on role_row.id = membership.role_id
  where membership.user_id = (event ->> 'user_id')::uuid
    and membership.status = 'active'
    and role_row.scope = 'operator';

  if jsonb_array_length(active_operator_ids) > 0 then
    claims := jsonb_set(coalesce(claims, '{}'::jsonb), '{user_role}', '"operator"'::jsonb, true);
    claims := jsonb_set(claims, '{operator_ids}', active_operator_ids, true);
  else
    claims := (coalesce(claims, '{}'::jsonb) - 'user_role') - 'operator_ids';
  end if;

  return jsonb_build_object('claims', claims);
end;
$function$;

REVOKE ALL ON FUNCTION "public"."custom_access_token_hook"(jsonb) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.ensure_user_operator (
  p_user_id  uuid,
  p_metadata jsonb,
  p_email    text
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  owner_role_id uuid;
  v_operator_id uuid;
begin
  insert into public.profiles (id, full_name, avatar_url, phone)
  values (p_user_id, p_metadata->>'full_name', p_metadata->>'avatar_url', p_metadata->>'phone')
  on conflict (id) do nothing;

  select id into owner_role_id
  from public.roles
  where scope = 'operator' and operator_id is null
    and name = 'Owner' and is_system = true;

  if owner_role_id is null then
    raise exception 'System operator Owner role is missing; seed the role tables before creating auth users.';
  end if;

  select o.id into v_operator_id from public.operators as o where o.owner_id = p_user_id
  order by o.created_at, o.id limit 1;

  if v_operator_id is null then
    insert into public.operators (owner_id)
    values (p_user_id) returning id into v_operator_id;
  end if;

  insert into public.operator_members (operator_id, user_id, role_id, status)
  values (v_operator_id, p_user_id, owner_role_id, 'active')
  on conflict (operator_id, user_id) do update
    set role_id = excluded.role_id, status = 'active';
end $function$;

REVOKE ALL ON FUNCTION "public"."ensure_user_operator"(uuid, jsonb, text) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.find_or_create_customer (
  p_name  text,
  p_phone text,
  p_email text
)
  RETURNS uuid
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_name text := nullif(trim(p_name), '');
  v_phone text := nullif(trim(p_phone), '');
  v_phone_key text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), '');
  v_email text := nullif(lower(trim(p_email)), '');
  v_key text;
  v_matches uuid[];
  v_customer uuid;
begin
  if v_name is null then raise exception 'customer name is required'; end if;

  for v_key in
    select lock_key from unnest(array[
      case when v_phone_key is not null then 'phone:' || v_phone_key end,
      case when v_email is not null then 'email:' || v_email end
    ]) as locks(lock_key)
    where lock_key is not null order by lock_key
  loop
    perform pg_advisory_xact_lock(hashtextextended(v_key, 0));
  end loop;

  select array_agg(distinct c.id) into v_matches
  from customers c
  where (v_phone_key is not null and regexp_replace(coalesce(c.phone, ''), '[^0-9]', '', 'g') = v_phone_key)
     or (v_email is not null and lower(c.email) = v_email);

  if coalesce(cardinality(v_matches), 0) > 1 then
    raise exception 'customer phone and email belong to different records';
  elsif cardinality(v_matches) = 1 then
    v_customer := v_matches[1];
    update customers set name = v_name,
      phone = coalesce(v_phone, phone), email = coalesce(v_email, email)
    where id = v_customer;
    return v_customer;
  end if;

  insert into customers (name, phone, email)
  values (v_name, v_phone, v_email)
  returning id into v_customer;
  return v_customer;
end $function$;

REVOKE ALL ON FUNCTION "public"."find_or_create_customer"(text, text, text) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.handle_new_user()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
begin
  perform public.ensure_user_operator(new.id, new.raw_user_meta_data, new.email);
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.has_operator_perm (
  op   uuid,
  perm text
)
  RETURNS boolean
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  select exists (
    select 1 from operator_members m
    join role_permissions rp on rp.role_id = m.role_id
    where m.operator_id = op and m.user_id = (select auth.uid())
      and m.status = 'active' and rp.permission_key = perm);
$function$;

REVOKE ALL ON FUNCTION "public"."has_operator_perm"(uuid, text) FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.has_platform_perm (
  perm text
)
  RETURNS boolean
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  select exists (
    select 1 from platform_members m
    join role_permissions rp on rp.role_id = m.role_id
    where m.user_id = (select auth.uid()) and m.status = 'active' and rp.permission_key = perm);
$function$;

REVOKE ALL ON FUNCTION "public"."has_platform_perm"(text) FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.is_operator_member (
  op uuid
)
  RETURNS boolean
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  select exists (select 1 from operator_members
    where operator_id = op and user_id = (select auth.uid()) and status = 'active');
$function$;

REVOKE ALL ON FUNCTION "public"."is_operator_member"(uuid) FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.prevent_duplicate_trip()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
begin
  if new.status not in ('draft', 'scheduled') then return new; end if;
  -- Leave edits that keep the schedule alone.
  if tg_op = 'UPDATE' and old.status in ('draft', 'scheduled')
     and (old.vehicle_id, old.operating_days, old.time_zone)
       is not distinct from (new.vehicle_id, new.operating_days, new.time_zone) then
    return new;
  end if;
  perform assert_trip_not_duplicate(new);
  return new;
end $function$;

REVOKE ALL ON FUNCTION "public"."prevent_duplicate_trip"() FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.prevent_duplicate_trip_departure()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_trip trips%rowtype;
begin
  select * into v_trip from trips where id = new.trip_id;
  if v_trip.operating_days is not null and v_trip.status in ('draft', 'scheduled')
     and not exists (select 1 from trip_stops
                     where trip_id = new.trip_id and stop_order < new.stop_order) then
    perform assert_trip_not_duplicate(v_trip);
  end if;
  return new;
end $function$;

REVOKE ALL ON FUNCTION "public"."prevent_duplicate_trip_departure"() FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.protect_booked_trip_stop()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
begin
  -- Same row lock as the booking functions, so a concurrent booking is not missed.
  perform 1 from trips where id = old.trip_id for update;
  if exists (select 1 from booking_seats
             where trip_id = old.trip_id
               and segment_no in (old.stop_order - 1, old.stop_order)) then
    raise exception 'trip stop is used by bookings' using errcode = '23503';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $function$;

REVOKE ALL ON FUNCTION "public"."protect_booked_trip_stop"() FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.provision_current_user_operator()
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  current_user_id uuid := auth.uid();
  current_user_metadata jsonb;
  current_user_email text;
begin
  if current_user_id is null then
    raise exception 'Authentication is required.' using errcode = '28000';
  end if;
  select raw_user_meta_data, email into current_user_metadata, current_user_email
  from auth.users where id = current_user_id;
  if not found then
    raise exception 'Authenticated user was not found.' using errcode = '28000';
  end if;
  perform public.ensure_user_operator(current_user_id, current_user_metadata, current_user_email);
end $function$;

REVOKE ALL ON FUNCTION "public"."provision_current_user_operator"() FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.release_expired_bookings()
  RETURNS void
  LANGUAGE sql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  with x as (update bookings set status = 'cancelled'
             where status = 'pending' and expires_at < now() returning id)
  update booking_seats set active = false where booking_id in (select id from x);
$function$;

REVOKE ALL ON FUNCTION "public"."release_expired_bookings"() FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.review_booking_payment (
  p_vehicle  uuid,
  p_booking  uuid,
  p_operator uuid,
  p_actor    uuid,
  p_decision text
)
  RETURNS public.payment_status
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_status payment_status;
begin
  if p_decision is null or p_decision not in ('confirm', 'reject') then
    raise exception 'invalid payment review decision';
  end if;

  update bookings b
  set payment_status = case p_decision
    when 'confirm' then 'verified'::payment_status
    else 'rejected'::payment_status
  end
  where b.id = p_booking
    and b.operator_id = p_operator
    and b.payment_status = 'submitted'
    and exists (
      select 1 from trips t
      where t.id = b.trip_id and t.vehicle_id = p_vehicle
    )
  returning b.payment_status into v_status;

  if v_status is null then
    raise exception 'booking payment is not awaiting review' using errcode = 'P0001';
  end if;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (
    p_actor,
    case p_decision when 'confirm' then 'booking.payment_verified' else 'booking.payment_rejected' end,
    'booking',
    p_booking,
    jsonb_build_object('payment_status', v_status)
  );
  return v_status;
end $function$;

REVOKE ALL ON FUNCTION "public"."review_booking_payment"(uuid, uuid, uuid, uuid, text) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.search_available_routes (
  p_from        text,
  p_to          text,
  p_travel_date date,
  p_min_seats   integer,
  p_time_zone   text
)
  RETURNS TABLE (
    trip_id              uuid,
    operator_id          uuid,
    operator_name        text,
    vehicle_id           uuid,
    vehicle_name         text,
    plate_no             text,
    trip_origin          text,
    trip_destination     text,
    trip_departs_at      timestamp with time zone,
    trip_arrives_at      timestamp with time zone,
    from_stop_order      integer,
    to_stop_order        integer,
    travel_date          date,
    travel_time_minutes  integer,
    available_seat_count integer
  )
  LANGUAGE sql
  STABLE
  SET search_path TO 'public'
  AS $function$
  with
  route_options as (
    select
      pair.trip_id,
      pair.operator_id,
      pair.operator_name,
      pair.vehicle_id,
      pair.vehicle_name,
      pair.plate_no,
      pair.vehicle_seat_count,
      pair.trip_origin,
      pair.trip_destination,
      pair.operating_days,
      pair.pickup_order,
      pair.dropoff_order,
      (p_travel_date + pair.first_stop_time) at time zone pair.time_zone as trip_departs_at,
      (p_travel_date + pair.last_stop_time) at time zone pair.time_zone as trip_arrives_at,
      p_travel_date as service_date,
      coalesce(
        pair.pickup_departs_at,
        pair.pickup_arrives_at,
        (p_travel_date + coalesce(pair.pickup_departs_time, pair.pickup_arrives_time)) at time zone pair.time_zone
      ) as pickup_at,
      coalesce(
        pair.dropoff_arrives_at,
        pair.dropoff_departs_at,
        (p_travel_date + coalesce(pair.dropoff_arrives_time, pair.dropoff_departs_time)) at time zone pair.time_zone
      ) as dropoff_at
    from public.search_route_stop_pairs pair
    where lower(pair.trip_origin) = lower(trim(p_from))
      and lower(pair.trip_destination) = lower(trim(p_to))
  ),
  scheduled_routes as (
    select
      route.trip_id,
      route.operator_id,
      route.operator_name,
      route.vehicle_id,
      route.vehicle_name,
      route.plate_no,
      route.vehicle_seat_count,
      route.trip_origin,
      route.trip_destination,
      route.operating_days,
      route.pickup_order,
      route.dropoff_order,
      route.trip_departs_at,
      route.trip_arrives_at,
      route.service_date,
      route.pickup_at,
      route.dropoff_at
    from route_options route
    where route.pickup_at is not null
      and route.trip_departs_at is not null
      and route.trip_arrives_at is not null
      and (route.pickup_at at time zone p_time_zone)::date = p_travel_date
      and route.pickup_at > now()
      and (route.operating_days is null or extract(isodow from p_travel_date)::smallint = any(route.operating_days))
  ),
  route_inventory as (
    select
      route.trip_id,
      route.operator_id,
      route.operator_name,
      route.vehicle_id,
      route.vehicle_name,
      route.plate_no,
      route.trip_origin,
      route.trip_destination,
      route.trip_departs_at,
      route.trip_arrives_at,
      route.pickup_order,
      route.dropoff_order,
      route.service_date,
      route.pickup_at,
      route.dropoff_at,
      public.search_route_available_seats(
        route.trip_id,
        route.service_date,
        route.vehicle_seat_count,
        route.pickup_order,
        route.dropoff_order
      ) as available_seat_count
    from scheduled_routes route
  )
  select
    route.trip_id,
    route.operator_id,
    route.operator_name,
    route.vehicle_id,
    route.vehicle_name,
    route.plate_no,
    route.trip_origin,
    route.trip_destination,
    route.trip_departs_at,
    route.trip_arrives_at,
    route.pickup_order as from_stop_order,
    route.dropoff_order as to_stop_order,
    route.service_date as travel_date,
    ceil(extract(epoch from (route.dropoff_at - route.pickup_at)) / 60)::integer as travel_time_minutes,
    route.available_seat_count
  from route_inventory route
  where route.available_seat_count >= p_min_seats
  order by route.pickup_at, route.trip_id;
$function$;

REVOKE ALL ON FUNCTION "public"."search_available_routes"(text, text, date, integer, text) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.search_route_available_seats (
  p_trip_id            uuid,
  p_service_date       date,
  p_vehicle_seat_count integer,
  p_from_stop_order    integer,
  p_to_stop_order      integer
)
  RETURNS integer
  LANGUAGE sql
  STABLE
  SET search_path TO 'public'
  AS $function$
  select count(distinct seat.seat_code)::integer
  from public.vehicle_layouts layout
  cross join lateral jsonb_array_elements(layout.seat_rows) as row_data(seats)
  cross join lateral jsonb_array_elements_text(
    case when jsonb_typeof(row_data.seats) = 'array' then row_data.seats else '[]'::jsonb end
  ) as seat(seat_code)
  where layout.seat_count = p_vehicle_seat_count
    and seat.seat_code <> 'D'
    and not exists (
      select 1
      from public.booking_seats reserved
      where reserved.trip_id = p_trip_id
        and reserved.service_date = p_service_date
        and reserved.active
        and reserved.seat_code = seat.seat_code
        and reserved.segment_no >= p_from_stop_order
        and reserved.segment_no < p_to_stop_order
    );
$function$;

REVOKE ALL ON FUNCTION "public"."search_route_available_seats"(uuid, date, integer, integer, integer) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.set_trips_updated_at()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  AS $function$
begin
  new.updated_at = now();
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.submit_guest_booking_payment (
  p_booking uuid,
  p_utr     text
)
  RETURNS uuid
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
declare
  v_booking bookings%rowtype;
begin
  if p_utr is null or p_utr !~ '^[A-Za-z0-9/-]{6,64}$' then
    raise exception 'invalid UPI transaction ID';
  end if;

  select * into v_booking from bookings where id = p_booking for update;
  if not found or v_booking.booked_by is not null then raise exception 'guest booking not found'; end if;
  if v_booking.status <> 'pending' or v_booking.payment_status <> 'not_submitted' then
    raise exception 'booking is not awaiting payment submission';
  end if;
  if v_booking.expires_at is null or v_booking.expires_at <= now() then
    raise exception 'booking payment hold expired';
  end if;
  if not exists (select 1 from booking_seats where booking_id = p_booking and active) then
    raise exception 'booking has no active seats';
  end if;

  update bookings
  set upi_transaction_id = p_utr,
      payment_status = 'submitted',
      status = 'confirmed',
      expires_at = null
  where id = p_booking;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (null, 'booking.payment_submitted', 'booking', p_booking,
          jsonb_build_object('payment_status', 'submitted'));
  return p_booking;
end $function$;

REVOKE ALL ON FUNCTION "public"."submit_guest_booking_payment"(uuid, text) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.taken_seats (
  p_trip      uuid,
  p_from_stop uuid,
  p_to_stop   uuid
)
  RETURNS text[]
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  with route as (
    select f.stop_order as from_order, t.stop_order as to_order
    from trip_stops f join trip_stops t on t.trip_id = f.trip_id
    where f.trip_id = p_trip and f.id = p_from_stop and t.id = p_to_stop
  )
  select coalesce(array_agg(distinct bs.seat_code order by bs.seat_code), '{}')
  from route r join booking_seats bs
    on bs.trip_id = p_trip and bs.active
   and bs.segment_no >= r.from_order and bs.segment_no < r.to_order;
$function$;

REVOKE ALL ON FUNCTION "public"."taken_seats"(uuid, uuid, uuid) FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.trip_departure_time (
  p_trip uuid
)
  RETURNS time WITHOUT time zone
  LANGUAGE sql
  STABLE
  SET search_path TO 'public'
  AS $function$
  select coalesce(departs_time, arrives_time) from trip_stops
  where trip_id = p_trip order by stop_order limit 1;
$function$;

REVOKE ALL ON FUNCTION "public"."trip_departure_time"(uuid) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.trip_drop_points (
  p_trip        uuid,
  p_pickup_stop uuid
)
  RETURNS TABLE (
    stop_id    uuid,
    stop_order integer,
    name       text,
    arrives_at timestamp with time zone,
    departs_at timestamp with time zone
  )
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  select drop_stop.id, drop_stop.stop_order, l.name,
         drop_stop.arrives_at, drop_stop.departs_at
  from trips t
  join trip_stops pickup on pickup.trip_id = t.id and pickup.id = p_pickup_stop
  join trip_stops drop_stop on drop_stop.trip_id = t.id
  join locations l on l.id = drop_stop.location_id
  where t.id = p_trip and t.status = 'scheduled'
    and drop_stop.stop_order > pickup.stop_order
    and (select count(*) from trip_stops r
         where r.trip_id = p_trip
           and r.stop_order between pickup.stop_order and drop_stop.stop_order)
       = drop_stop.stop_order - pickup.stop_order + 1
  order by drop_stop.stop_order;
$function$;

REVOKE ALL ON FUNCTION "public"."trip_drop_points"(uuid, uuid) FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.trip_pickup_points (
  p_trip uuid
)
  RETURNS TABLE (
    stop_id    uuid,
    stop_order integer,
    name       text,
    arrives_at timestamp with time zone,
    departs_at timestamp with time zone
  )
  LANGUAGE sql
  STABLE
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
  select s.id, s.stop_order, l.name, s.arrives_at, s.departs_at
  from trips t
  join trip_stops s on s.trip_id = t.id
  join locations l on l.id = s.location_id
  where t.id = p_trip and t.status = 'scheduled'
    and s.stop_order < (select max(last_stop.stop_order)
                        from trip_stops last_stop where last_stop.trip_id = p_trip)
    and (select count(*) from trip_stops r
         where r.trip_id = p_trip and r.stop_order >= s.stop_order)
       = (select max(last_stop.stop_order) - s.stop_order + 1
          from trip_stops last_stop where last_stop.trip_id = p_trip)
  order by s.stop_order;
$function$;

REVOKE ALL ON FUNCTION "public"."trip_pickup_points"(uuid) FROM PUBLIC, "anon";

CREATE OR REPLACE FUNCTION public.validate_booking_location_points()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO 'public'
  AS $function$
begin
  if new.pickup_point_id is null and new.dropoff_point_id is null then
    return new;
  end if;
  if new.pickup_point_id is null or new.dropoff_point_id is null then
    raise exception 'pickup and drop-off points are both required';
  end if;
  perform public.assert_booking_location_points(
    new.trip_id,
    new.start_stop_id,
    new.end_stop_id,
    new.pickup_point_id,
    new.dropoff_point_id
  );
  return new;
end $function$;

REVOKE ALL ON FUNCTION "public"."validate_booking_location_points"() FROM PUBLIC, "anon", "authenticated", "service_role";

ALTER TABLE "public"."agent_grants"
  ADD CONSTRAINT "agent_grants_agent_id_fkey" FOREIGN KEY (agent_id) REFERENCES public.agents(user_id) ON DELETE CASCADE;

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_agent_id_fkey" FOREIGN KEY (agent_id) REFERENCES public.agents(user_id);

ALTER TABLE "public"."booking_seats"
  ADD CONSTRAINT "booking_seats_booking_id_trip_id_fkey" FOREIGN KEY (booking_id, trip_id) REFERENCES public.bookings(id, trip_id) ON DELETE CASCADE;

ALTER TABLE "public"."booking_seats"
  ADD CONSTRAINT "booking_seats_booking_id_trip_id_service_date_fkey" FOREIGN KEY (booking_id, trip_id, service_date) REFERENCES public.bookings(id, trip_id, service_date)
    ON DELETE CASCADE;

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_payment_utr_check"
    CHECK
    ((((payment_status = 'not_submitted'::public.payment_status) AND (upi_transaction_id IS NULL)) OR ((payment_status <> 'not_submitted'::public.payment_status) AND
    (upi_transaction_id IS NOT NULL))));

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_total_amount_check" CHECK ((total_amount >= (0)::numeric));

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_upi_transaction_id_key" UNIQUE (upi_transaction_id);

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_customer_id_fkey" FOREIGN KEY (customer_id) REFERENCES public.customers(id);

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_dropoff_point_id_fkey" FOREIGN KEY (dropoff_point_id) REFERENCES public.location_points(id) ON DELETE RESTRICT;

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_pickup_point_id_fkey" FOREIGN KEY (pickup_point_id) REFERENCES public.location_points(id) ON DELETE RESTRICT;

ALTER TABLE "public"."location_points"
  ADD CONSTRAINT "location_points_location_id_fkey" FOREIGN KEY (location_id) REFERENCES public.locations(id) ON DELETE RESTRICT;

ALTER TABLE "public"."agent_grants"
  ADD CONSTRAINT "agent_grants_operator_id_fkey" FOREIGN KEY (operator_id) REFERENCES public.operators(id) ON DELETE CASCADE;

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_operator_id_fkey" FOREIGN KEY (operator_id) REFERENCES public.operators(id);

ALTER TABLE "public"."drivers"
  ADD CONSTRAINT "drivers_operator_id_fkey" FOREIGN KEY (operator_id) REFERENCES public.operators(id) ON DELETE CASCADE;

ALTER TABLE "public"."operator_members"
  ADD CONSTRAINT "operator_members_operator_id_fkey" FOREIGN KEY (operator_id) REFERENCES public.operators(id) ON DELETE CASCADE;

ALTER TABLE "public"."profiles"
  ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."agents"
  ADD CONSTRAINT "agents_user_id_fkey" FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_booked_by_fkey" FOREIGN KEY (booked_by) REFERENCES public.profiles(id);

ALTER TABLE "public"."drivers"
  ADD CONSTRAINT "drivers_user_id_fkey" FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."operator_members"
  ADD CONSTRAINT "operator_members_user_id_fkey" FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."operators"
  ADD CONSTRAINT "operators_owner_id_fkey" FOREIGN KEY (owner_id) REFERENCES public.profiles(id);

ALTER TABLE "public"."platform_members"
  ADD CONSTRAINT "platform_members_user_id_fkey" FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;

ALTER TABLE "public"."role_permissions"
  ADD CONSTRAINT "role_permissions_permission_key_fkey" FOREIGN KEY (permission_key) REFERENCES public.permissions(key) ON DELETE CASCADE;

ALTER TABLE "public"."roles"
  ADD CONSTRAINT "roles_operator_fk" FOREIGN KEY (operator_id) REFERENCES public.operators(id) ON DELETE CASCADE;

ALTER TABLE "public"."operator_members"
  ADD CONSTRAINT "operator_members_role_id_fkey" FOREIGN KEY (role_id) REFERENCES public.roles(id);

ALTER TABLE "public"."platform_members"
  ADD CONSTRAINT "platform_members_role_id_fkey" FOREIGN KEY (role_id) REFERENCES public.roles(id);

ALTER TABLE "public"."role_permissions"
  ADD CONSTRAINT "role_permissions_role_id_fkey" FOREIGN KEY (role_id) REFERENCES public.roles(id) ON DELETE CASCADE;

ALTER TABLE "public"."trip_stops"
  ADD CONSTRAINT "trip_stops_location_id_fkey" FOREIGN KEY (location_id) REFERENCES public.locations(id);

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_trip_id_end_stop_id_fkey" FOREIGN KEY (trip_id, end_stop_id) REFERENCES public.trip_stops(trip_id, id);

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_trip_id_start_stop_id_fkey" FOREIGN KEY (trip_id, start_stop_id) REFERENCES public.trip_stops(trip_id, id);

ALTER TABLE "public"."trip_seat_fares"
  ADD CONSTRAINT "trip_seat_fares_trip_id_from_stop_order_fkey" FOREIGN KEY (trip_id, from_stop_order) REFERENCES public.trip_stops(trip_id, stop_order) ON DELETE CASCADE;

ALTER TABLE "public"."trip_seat_fares"
  ADD CONSTRAINT "trip_seat_fares_trip_id_to_stop_order_fkey" FOREIGN KEY (trip_id, to_stop_order) REFERENCES public.trip_stops(trip_id, stop_order) ON DELETE CASCADE;

ALTER TABLE "public"."trips"
  ADD CONSTRAINT "trips_driver_user_id_fkey" FOREIGN KEY (driver_user_id) REFERENCES public.profiles(id);

ALTER TABLE "public"."trips"
  ADD CONSTRAINT "trips_operator_id_fkey" FOREIGN KEY (operator_id) REFERENCES public.operators(id) ON DELETE CASCADE;

ALTER TABLE "public"."bookings"
  ADD CONSTRAINT "bookings_trip_id_fkey" FOREIGN KEY (trip_id) REFERENCES public.trips(id);

ALTER TABLE "public"."trip_seat_fares"
  ADD CONSTRAINT "trip_seat_fares_trip_id_fkey" FOREIGN KEY (trip_id) REFERENCES public.trips(id) ON DELETE CASCADE;

ALTER TABLE "public"."trip_stops"
  ADD CONSTRAINT "trip_stops_trip_id_fkey" FOREIGN KEY (trip_id) REFERENCES public.trips(id) ON DELETE CASCADE;

ALTER TABLE "public"."vehicles"
  ADD CONSTRAINT "vehicles_operator_id_fkey" FOREIGN KEY (operator_id) REFERENCES public.operators(id) ON DELETE CASCADE;

ALTER TABLE "public"."agent_grants"
  ADD CONSTRAINT "agent_grants_vehicle_fk" FOREIGN KEY (vehicle_id) REFERENCES public.vehicles(id) ON DELETE CASCADE;

ALTER TABLE "public"."trips"
  ADD CONSTRAINT "trips_vehicle_id_fkey" FOREIGN KEY (vehicle_id) REFERENCES public.vehicles(id);

ALTER TABLE "public"."vehicles"
  ADD CONSTRAINT "vehicles_seat_count_fkey" FOREIGN KEY (seat_count) REFERENCES public.vehicle_layouts(seat_count);

ALTER TABLE "public"."vehicles"
  ADD CONSTRAINT "vehicles_vehicle_layout_id_seat_count_fkey" FOREIGN KEY (vehicle_layout_id, seat_count) REFERENCES public.vehicle_layouts(id, seat_count);

CREATE VIEW "public"."search_route_stop_pairs" WITH (security_invoker=true) AS  SELECT t.id AS trip_id,
    t.operator_id,
    owner_profile.full_name AS operator_name,
    t.vehicle_id,
    layout.name AS vehicle_name,
    vehicle.plate_no,
    vehicle.seat_count AS vehicle_seat_count,
    pickup_location.name AS trip_origin,
    dropoff_location.name AS trip_destination,
    ( SELECT COALESCE(first_stop.departs_time, first_stop.arrives_time) AS "coalesce"
           FROM public.trip_stops first_stop
          WHERE (first_stop.trip_id = t.id)
          ORDER BY first_stop.stop_order
         LIMIT 1) AS first_stop_time,
    ( SELECT COALESCE(last_stop.arrives_time, last_stop.departs_time) AS "coalesce"
           FROM public.trip_stops last_stop
          WHERE (last_stop.trip_id = t.id)
          ORDER BY last_stop.stop_order DESC
         LIMIT 1) AS last_stop_time,
    t.operating_days,
    t.time_zone,
    pickup.stop_order AS pickup_order,
    dropoff.stop_order AS dropoff_order,
    pickup.arrives_at AS pickup_arrives_at,
    pickup.departs_at AS pickup_departs_at,
    pickup.arrives_time AS pickup_arrives_time,
    pickup.departs_time AS pickup_departs_time,
    dropoff.arrives_at AS dropoff_arrives_at,
    dropoff.departs_at AS dropoff_departs_at,
    dropoff.arrives_time AS dropoff_arrives_time,
    dropoff.departs_time AS dropoff_departs_time
   FROM ((((((((public.trips t
     JOIN public.operators operator_row ON ((operator_row.id = t.operator_id)))
     JOIN public.profiles owner_profile ON ((owner_profile.id = operator_row.owner_id)))
     JOIN public.vehicles vehicle ON ((vehicle.id = t.vehicle_id)))
     JOIN public.vehicle_layouts layout ON ((layout.id = vehicle.vehicle_layout_id)))
     JOIN public.trip_stops pickup ON ((pickup.trip_id = t.id)))
     JOIN public.locations pickup_location ON ((pickup_location.id = pickup.location_id)))
     JOIN public.trip_stops dropoff ON ((dropoff.trip_id = t.id)))
     JOIN public.locations dropoff_location ON ((dropoff_location.id = dropoff.location_id)))
  WHERE ((t.status = 'scheduled'::text) AND (vehicle.status = 'active'::public.vehicle_status) AND (dropoff.stop_order > pickup.stop_order) AND (( SELECT count(*) AS count
           FROM public.trip_stops route_stop
          WHERE ((route_stop.trip_id = t.id) AND ((route_stop.stop_order >= pickup.stop_order) AND (route_stop.stop_order <= dropoff.stop_order)))) = ((dropoff.stop_order - pickup.stop_order) + 1)));

REVOKE ALL ON TABLE "public"."search_route_stop_pairs" FROM "anon", "authenticated";

CREATE INDEX booking_seats_by_booking ON public.booking_seats USING btree (booking_id);

CREATE UNIQUE INDEX booking_seats_one_active_seat_segment ON public.booking_seats USING btree (trip_id, service_date, seat_code, segment_no)
  WHERE active;

CREATE INDEX bookings_booked_by_idx ON public.bookings USING btree (booked_by);

CREATE INDEX bookings_customer_id_idx ON public.bookings USING btree (customer_id);

CREATE INDEX bookings_operator_id_idx ON public.bookings USING btree (operator_id);

CREATE INDEX bookings_trip_id_idx ON public.bookings USING btree (trip_id);

CREATE INDEX customers_email_lower_idx ON public.customers USING btree (lower(email));

CREATE INDEX customers_phone_normalized_idx ON public.customers USING btree (regexp_replace(COALESCE(phone, ''::text), '[^0-9]'::text, ''::text, 'g'::text));

CREATE INDEX drivers_user_id_idx ON public.drivers USING btree (user_id);

CREATE INDEX location_points_active_by_location ON public.location_points USING btree (location_id, point_type, display_order, name)
  WHERE is_active;

CREATE INDEX locations_name_lower_idx ON public.locations USING btree (lower(name));

CREATE INDEX operator_members_user_id_idx ON public.operator_members USING btree (user_id);

CREATE INDEX trip_stops_location_id_idx ON public.trip_stops USING btree (location_id);

CREATE INDEX trips_driver_user_id_idx ON public.trips USING btree (driver_user_id);

CREATE INDEX trips_operator_id_idx ON public.trips USING btree (operator_id);

CREATE INDEX trips_status_idx ON public.trips USING btree (status);

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

CREATE TRIGGER bookings_validate_location_points
  BEFORE INSERT OR UPDATE OF trip_id, start_stop_id, end_stop_id, pickup_point_id, dropoff_point_id ON public.bookings
  FOR EACH ROW
  EXECUTE FUNCTION public.validate_booking_location_points();

CREATE TRIGGER trip_stops_prevent_duplicate
  AFTER INSERT OR UPDATE OF departs_time, arrives_time, stop_order ON public.trip_stops
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_duplicate_trip_departure();

CREATE TRIGGER trip_stops_protect_delete
  BEFORE DELETE ON public.trip_stops
  FOR EACH ROW
  EXECUTE FUNCTION public.protect_booked_trip_stop();

CREATE TRIGGER trip_stops_protect_renumber
  BEFORE UPDATE OF trip_id, stop_order ON public.trip_stops
  FOR EACH ROW
  WHEN (((old.trip_id IS DISTINCT FROM new.trip_id) OR (old.stop_order IS DISTINCT FROM new.stop_order)))
  EXECUTE FUNCTION public.protect_booked_trip_stop();

CREATE TRIGGER trips_prevent_duplicate
  BEFORE INSERT OR UPDATE OF vehicle_id, operating_days, time_zone, status ON public.trips
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_duplicate_trip();

CREATE TRIGGER trips_set_updated_at
  BEFORE UPDATE ON public.trips
  FOR EACH ROW
  EXECUTE FUNCTION public.set_trips_updated_at();

CREATE POLICY "agent_grants_select" ON "public"."agent_grants"
  FOR SELECT
  TO "authenticated"
  USING (((agent_id = ( SELECT auth.uid() AS uid)) OR public.has_operator_perm(operator_id, 'agents.manage'::text)));

CREATE POLICY "agent_grants_write" ON "public"."agent_grants"
  FOR ALL
  TO "authenticated"
  USING (public.has_operator_perm(operator_id, 'agents.manage'::text))
  WITH CHECK (public.has_operator_perm(operator_id, 'agents.manage'::text));

CREATE POLICY "agents_select" ON "public"."agents"
  FOR SELECT
  TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.has_platform_perm('users.view'::text)));

CREATE POLICY "audit_select" ON "public"."audit_log"
  FOR SELECT
  TO "authenticated"
  USING (public.has_platform_perm('bookings.view_all'::text));

CREATE POLICY "booking_seats_select" ON "public"."booking_seats"
  FOR SELECT
  TO "authenticated"
  USING ((EXISTS ( SELECT 1
   FROM public.bookings b
  WHERE (b.id = booking_seats.booking_id))));

CREATE POLICY "bookings_select" ON "public"."bookings"
  FOR SELECT
  TO "authenticated"
  USING
    (((customer_id = ( SELECT auth.uid() AS uid)) OR (booked_by = ( SELECT auth.uid() AS uid)) OR public.has_operator_perm(operator_id, 'bookings.view'::text) OR
    public.has_platform_perm('bookings.view_all'::text)));

CREATE POLICY "customers_select" ON "public"."customers"
  FOR SELECT
  TO "authenticated"
  USING ((id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "drivers_select" ON "public"."drivers"
  FOR SELECT
  TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.has_operator_perm(operator_id, 'drivers.manage'::text)));

CREATE POLICY "drivers_write" ON "public"."drivers"
  FOR ALL
  TO "authenticated"
  USING (public.has_operator_perm(operator_id, 'drivers.manage'::text))
  WITH CHECK (public.has_operator_perm(operator_id, 'drivers.manage'::text));

CREATE POLICY "locations_select" ON "public"."locations"
  FOR SELECT
  TO "authenticated"
  USING ((EXISTS ( SELECT 1
   FROM (public.trip_stops s
     JOIN public.trips t ON ((t.id = s.trip_id)))
  WHERE ((s.location_id = locations.id) AND ((t.status = 'scheduled'::text) OR public.is_operator_member(t.operator_id))))));

CREATE POLICY "op_members_select" ON "public"."operator_members"
  FOR SELECT
  TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.has_operator_perm(operator_id, 'staff.view'::text)));

CREATE POLICY "operators_select" ON "public"."operators"
  FOR SELECT
  TO "authenticated"
  USING
    (((status = 'approved'::public.operator_status) OR (owner_id = ( SELECT auth.uid() AS uid)) OR public.is_operator_member(id) OR
    public.has_platform_perm('operators.review'::text)));

CREATE POLICY "operators_update" ON "public"."operators"
  FOR UPDATE
  TO "authenticated"
  USING (public.has_operator_perm(id, 'operator.manage'::text))
  WITH CHECK (public.has_operator_perm(id, 'operator.manage'::text));

CREATE POLICY "permissions_select" ON "public"."permissions"
  FOR SELECT
  TO "authenticated"
  USING (true);

CREATE POLICY "platform_members_select" ON "public"."platform_members"
  FOR SELECT
  TO "authenticated"
  USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.has_platform_perm('platform_staff.manage'::text)));

CREATE POLICY "profiles_select" ON "public"."profiles"
  FOR SELECT
  TO "authenticated"
  USING (((id = ( SELECT auth.uid() AS uid)) OR public.has_platform_perm('users.view'::text)));

CREATE POLICY "profiles_update" ON "public"."profiles"
  FOR UPDATE
  TO "authenticated"
  USING ((id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "role_perms_select" ON "public"."role_permissions"
  FOR SELECT
  TO "authenticated"
  USING (true);

CREATE POLICY "roles_select" ON "public"."roles"
  FOR SELECT
  TO "authenticated"
  USING (((operator_id IS NULL) OR public.is_operator_member(operator_id)));

CREATE POLICY "trip_seat_fares_select" ON "public"."trip_seat_fares"
  FOR SELECT
  TO "authenticated"
  USING ((EXISTS ( SELECT 1
   FROM public.trips t
  WHERE ((t.id = trip_seat_fares.trip_id) AND ((t.status = 'scheduled'::text) OR public.is_operator_member(t.operator_id))))));

CREATE POLICY "trip_seat_fares_write" ON "public"."trip_seat_fares"
  FOR ALL
  TO "authenticated"
  USING ((EXISTS ( SELECT 1
   FROM public.trips t
  WHERE ((t.id = trip_seat_fares.trip_id) AND public.has_operator_perm(t.operator_id, 'trips.manage'::text)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM public.trips t
  WHERE ((t.id = trip_seat_fares.trip_id) AND public.has_operator_perm(t.operator_id, 'trips.manage'::text)))));

CREATE POLICY "trip_stops_select" ON "public"."trip_stops"
  FOR SELECT
  TO "authenticated"
  USING ((EXISTS ( SELECT 1
   FROM public.trips t
  WHERE ((t.id = trip_stops.trip_id) AND ((t.status = 'scheduled'::text) OR public.is_operator_member(t.operator_id))))));

CREATE POLICY "trip_stops_write" ON "public"."trip_stops"
  FOR ALL
  TO "authenticated"
  USING ((EXISTS ( SELECT 1
   FROM public.trips t
  WHERE ((t.id = trip_stops.trip_id) AND public.has_operator_perm(t.operator_id, 'trips.manage'::text)))))
  WITH CHECK ((EXISTS ( SELECT 1
   FROM public.trips t
  WHERE ((t.id = trip_stops.trip_id) AND public.has_operator_perm(t.operator_id, 'trips.manage'::text)))));

CREATE POLICY "trips_select" ON "public"."trips"
  FOR SELECT
  TO "authenticated"
  USING (((status = 'scheduled'::text) OR public.is_operator_member(operator_id) OR (driver_user_id = ( SELECT auth.uid() AS uid))));

CREATE POLICY "trips_write" ON "public"."trips"
  FOR ALL
  TO "authenticated"
  USING (public.has_operator_perm(operator_id, 'trips.manage'::text))
  WITH CHECK (public.has_operator_perm(operator_id, 'trips.manage'::text));

CREATE POLICY "vehicles_select" ON "public"."vehicles"
  FOR SELECT
  TO "authenticated"
  USING (public.is_operator_member(operator_id));

CREATE POLICY "vehicles_write" ON "public"."vehicles"
  FOR ALL
  TO "authenticated"
  USING (public.has_operator_perm(operator_id, 'vehicles.manage'::text))
  WITH CHECK (public.has_operator_perm(operator_id, 'vehicles.manage'::text));

COMMENT ON FUNCTION "public"."search_available_routes"(text, text, date, integer, text) IS 'Finds available trip segments between the requested stops and service date.';

COMMENT ON FUNCTION "public"."search_route_available_seats"(uuid, date, integer, integer, integer) IS 'Counts layout seats not reserved over the trip segment range between two stops.';

COMMENT ON VIEW "public"."search_route_stop_pairs" IS 'Scheduled trips paired with valid pickup and dropoff rows from trip_stops.';

GRANT EXECUTE ON FUNCTION "public"."agent_can_book"(uuid, uuid) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."agent_can_book"(uuid, uuid) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."agent_can_book"(uuid, uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."agent_can_book"(uuid, uuid) TO "service_role";

REVOKE ALL ON FUNCTION "public"."assert_booking_location_points"(uuid, uuid, uuid, uuid, uuid) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."assert_booking_location_points"(uuid, uuid, uuid, uuid, uuid) TO "postgres";

REVOKE ALL ON FUNCTION "public"."assert_trip_not_duplicate"(public.trips) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."assert_trip_not_duplicate"(public.trips) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."assert_trip_not_duplicate"(public.trips) TO "service_role";

REVOKE ALL ON FUNCTION "public"."book_guest_seats"(uuid, uuid, uuid, text[], text, text, text, date) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."book_guest_seats"(uuid, uuid, uuid, text[], text, text, text, date) TO "postgres";

REVOKE ALL ON FUNCTION "public"."book_guest_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, text, date) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."book_guest_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, text, date) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."book_guest_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, text, date) TO "service_role";

REVOKE ALL ON FUNCTION "public"."book_seats"(uuid, uuid, uuid, text[], text, text, date) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."book_seats"(uuid, uuid, uuid, text[], text, text, date) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."book_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, date) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."book_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, date) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."book_seats_with_points"(uuid, uuid, uuid, text[], uuid, uuid, text, text, date) TO "postgres";

REVOKE ALL ON FUNCTION "public"."custom_access_token_hook"(jsonb) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."custom_access_token_hook"(jsonb) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."custom_access_token_hook"(jsonb) TO "service_role", "supabase_auth_admin";

REVOKE ALL ON FUNCTION "public"."ensure_user_operator"(uuid, jsonb, text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."ensure_user_operator"(uuid, jsonb, text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."ensure_user_operator"(uuid, jsonb, text) TO "service_role";

REVOKE ALL ON FUNCTION "public"."find_or_create_customer"(text, text, text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."find_or_create_customer"(text, text, text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."find_or_create_customer"(text, text, text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."handle_new_user"() TO PUBLIC, "anon", "authenticated";

REVOKE ALL ON FUNCTION "public"."handle_new_user"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."handle_new_user"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."handle_new_user"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."has_operator_perm"(uuid, text) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."has_operator_perm"(uuid, text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."has_operator_perm"(uuid, text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."has_operator_perm"(uuid, text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."has_platform_perm"(text) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."has_platform_perm"(text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."has_platform_perm"(text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."has_platform_perm"(text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."is_operator_member"(uuid) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."is_operator_member"(uuid) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."is_operator_member"(uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."is_operator_member"(uuid) TO "service_role";

REVOKE ALL ON FUNCTION "public"."prevent_duplicate_trip"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."prevent_duplicate_trip"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."prevent_duplicate_trip"() TO "service_role";

REVOKE ALL ON FUNCTION "public"."prevent_duplicate_trip_departure"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."prevent_duplicate_trip_departure"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."prevent_duplicate_trip_departure"() TO "service_role";

REVOKE ALL ON FUNCTION "public"."protect_booked_trip_stop"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."protect_booked_trip_stop"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."protect_booked_trip_stop"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."provision_current_user_operator"() TO "authenticated";

REVOKE ALL ON FUNCTION "public"."provision_current_user_operator"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."provision_current_user_operator"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."provision_current_user_operator"() TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."release_expired_bookings"() TO "authenticated";

REVOKE ALL ON FUNCTION "public"."release_expired_bookings"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."release_expired_bookings"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."release_expired_bookings"() TO "service_role";

REVOKE ALL ON FUNCTION "public"."review_booking_payment"(uuid, uuid, uuid, uuid, text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."review_booking_payment"(uuid, uuid, uuid, uuid, text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."review_booking_payment"(uuid, uuid, uuid, uuid, text) TO "service_role";

REVOKE ALL ON FUNCTION "public"."search_available_routes"(text, text, date, integer, text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."search_available_routes"(text, text, date, integer, text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."search_available_routes"(text, text, date, integer, text) TO "service_role";

REVOKE ALL ON FUNCTION "public"."search_route_available_seats"(uuid, date, integer, integer, integer) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."search_route_available_seats"(uuid, date, integer, integer, integer) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."search_route_available_seats"(uuid, date, integer, integer, integer) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."set_trips_updated_at"() TO PUBLIC, "anon", "authenticated";

REVOKE ALL ON FUNCTION "public"."set_trips_updated_at"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."set_trips_updated_at"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."set_trips_updated_at"() TO "service_role";

REVOKE ALL ON FUNCTION "public"."submit_guest_booking_payment"(uuid, text) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."submit_guest_booking_payment"(uuid, text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."submit_guest_booking_payment"(uuid, text) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."taken_seats"(uuid, uuid, uuid) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."taken_seats"(uuid, uuid, uuid) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."taken_seats"(uuid, uuid, uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."taken_seats"(uuid, uuid, uuid) TO "service_role";

REVOKE ALL ON FUNCTION "public"."trip_departure_time"(uuid) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."trip_departure_time"(uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."trip_departure_time"(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."trip_drop_points"(uuid, uuid) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."trip_drop_points"(uuid, uuid) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."trip_drop_points"(uuid, uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."trip_drop_points"(uuid, uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION "public"."trip_pickup_points"(uuid) TO "authenticated";

REVOKE ALL ON FUNCTION "public"."trip_pickup_points"(uuid) FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."trip_pickup_points"(uuid) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."trip_pickup_points"(uuid) TO "service_role";

REVOKE ALL ON FUNCTION "public"."validate_booking_location_points"() FROM "postgres";

GRANT EXECUTE ON FUNCTION "public"."validate_booking_location_points"() TO "postgres";

REVOKE ALL ON SEQUENCE "public"."audit_log_id_seq" FROM "anon";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."audit_log_id_seq" TO "anon";

REVOKE ALL ON SEQUENCE "public"."audit_log_id_seq" FROM "authenticated";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."audit_log_id_seq" TO "authenticated";

REVOKE ALL ON SEQUENCE "public"."audit_log_id_seq" FROM "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."audit_log_id_seq" TO "postgres";

REVOKE ALL ON SEQUENCE "public"."audit_log_id_seq" FROM "service_role";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."audit_log_id_seq" TO "service_role";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."booking_number_seq" TO "anon", "authenticated";

REVOKE ALL ON SEQUENCE "public"."booking_number_seq" FROM "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."booking_number_seq" TO "postgres";

GRANT SELECT, UPDATE, USAGE ON SEQUENCE "public"."booking_number_seq" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."agent_grants" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."agent_grants" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."agent_grants" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."agent_grants" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."agents" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."agents" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."agents" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."agents" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."audit_log" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."audit_log" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."audit_log" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."audit_log" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."booking_seats" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."booking_seats" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."booking_seats" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."booking_seats" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."bookings" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."bookings" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."bookings" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."bookings" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."customers" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."customers" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."customers" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."customers" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."drivers" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."drivers" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."drivers" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."drivers" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."location_points" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."location_points" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."location_points" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."location_points" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."locations" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."locations" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."locations" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."locations" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."operator_members" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."operator_members" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."operator_members" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."operator_members" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."operators" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."operators" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."operators" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."operators" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."permissions" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."permissions" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."permissions" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."permissions" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."platform_members" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."platform_members" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."platform_members" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."platform_members" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."profiles" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."profiles" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."profiles" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."profiles" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."role_permissions" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."role_permissions" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."role_permissions" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."role_permissions" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."roles" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."roles" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."roles" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."roles" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trip_seat_fares" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."trip_seat_fares" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trip_seat_fares" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trip_seat_fares" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trip_stops" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."trip_stops" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trip_stops" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trip_stops" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trips" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."trips" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trips" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trips" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."vehicle_layouts" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."vehicle_layouts" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."vehicle_layouts" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."vehicle_layouts" TO "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."vehicles" TO "anon", "authenticated";

REVOKE ALL ON TABLE "public"."vehicles" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."vehicles" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."vehicles" TO "service_role";

REVOKE ALL ON TABLE "public"."search_route_stop_pairs" FROM "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."search_route_stop_pairs" TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."search_route_stop_pairs" TO "service_role";

