# API Reference

## Search Available Routes

**Method:** `POST`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/search-available-routes`

**Request:**

```json
{
  "from": "Darjeeling",
  "to": "Siliguri",
  "travelDate": "2026-12-06",
  "minSeats": 1
}
```

Trips are listed only for vehicles that are `active` and whose operator has a UPI ID saved (blank counts as not set).

**Response:**

```json
{
  "routes": [
    {
      "trip_id": "50000000-0000-4000-8000-000000000001",
      "operator_id": "20000000-0000-4000-8000-000000000001",
      "operator_name": "Himalayan Valley Travels",
      "vehicle_id": "40000000-0000-4000-8000-000000000001",
      "vehicle_name": "WB-73A-1001",
      "plate_no": "WB-73A-1001",
      "vehicle_image_url": "https://example.supabase.co/storage/v1/object/public/vehicle-layout-images/defaults/vehicle.jpg",
      "trip_origin": "Darjeeling",
      "trip_destination": "Siliguri",
      "trip_departs_at": "2026-12-06T00:30:00+00:00",
      "trip_arrives_at": "2026-12-06T05:00:00+00:00",
      "from_stop_order": 1,
      "to_stop_order": 4,
      "travel_date": "2026-12-06",
      "travel_time_minutes": 270,
      "available_seat_count": 4,
      "min_fare": 500,
      "max_fare": 1750
    }
  ]
}
```

## Get Vehicle Seats

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/get-vehicle-seats?vehicle_id=40000000-0000-4000-8000-000000000001&trip_id=50000000-0000-4000-8000-000000000001&from_stop_order=1&to_stop_order=4&travel_date=2026-12-06`

`vehicle_image_url` always has a value: when the layout has no vehicle photo, the default image (`defaults/vehicle.jpg`) is returned. `seat_layout_image_url` is `null` when no seat-layout image is uploaded. The response includes vehicle and seat-layout details, stop IDs and location names for the selected segment, available seat statuses, and active `pickup_points` for the origin and `dropoff_points` for the destination. Pickup results include only `pickup`/`both` points; drop-off results include only `dropoff`/`both` points. Each option includes its ID and passenger-facing name.

`travel_date` cannot be in the past (Asia/Kolkata, matching `search-available-routes`); past dates return HTTP `400`.

```json
{
  "vehicle": {
    "trip_id": "50000000-0000-4000-8000-000000000001",
    "vehicle_id": "40000000-0000-4000-8000-000000000001",
    "vehicle_name": "Standard 5-seater",
    "plate_no": "WB-73A-1001",
    "seat_count": 5,
    "seat_rows": [["A1", "A2"]],
    "vehicle_image_url": "https://example.supabase.co/storage/v1/object/public/vehicle-layout-images/defaults/vehicle.jpg",
    "seat_layout_image_url": "https://example.supabase.co/storage/v1/object/public/vehicle-layout-images/seats.webp",
    "from_stop_id": "51000000-0000-4000-8000-000000000001",
    "to_stop_id": "51000000-0000-4000-8000-000000000004",
    "origin_name": "Darjeeling",
    "destination_name": "Siliguri",
    "seats": [{ "seat_code": "A1", "booked": false, "total_price": 500 }],
    "pickup_points": [{ "id": "61000000-0000-4000-8000-000000000004", "point_type": "both", "name": "Chowk Bazaar" }],
    "dropoff_points": [{ "id": "61000000-0000-4000-8000-000000000006", "point_type": "dropoff", "name": "Railway Station" }]
  }
}
```

## Booking Summary

Public (no authentication) and read-only. Returns the review shown before a customer pays: the route, the named boarding and drop-off points, operator and seats, a server-computed fare breakdown and total, and the customer details. It reserves nothing and reads no stored customer data; `customer` only echoes what the caller sent (trimmed, email lowercased). Responses are sent with `Cache-Control: no-store`.

It takes the same body as `create-booking` and applies the same rules, so a summary that loads can be booked.

**Method:** `POST`

**Endpoint:** `https://<project>.supabase.co/functions/v1/booking-summary`

```json
{
  "trip_id": "50000000-0000-4000-8000-000000000001",
  "pickup_stop_id": "70000000-0000-4000-8000-000000000001",
  "dropoff_stop_id": "70000000-0000-4000-8000-000000000004",
  "pickup_point_id": "61000000-0000-4000-8000-000000000004",
  "dropoff_point_id": "61000000-0000-4000-8000-000000000002",
  "travel_date": "2027-01-04",
  "seat_codes": ["1A", "2A", "2B"],
  "customer_name": "Asha Rao",
  "customer_phone": "9845012345",
  "customer_email": "asha@example.com"
}
```

**Response `200`:**

```json
{
  "summary": {
    "trip_id": "50000000-0000-4000-8000-000000000001",
    "travel_date": "2027-01-04",
    "origin": "Darjeeling",
    "destination": "Siliguri",
    "departs_at": "2027-01-04T00:30:00.000Z",
    "arrives_at": "2027-01-04T05:00:00.000Z",
    "duration_minutes": 270,
    "pickup_point": { "id": "61000000-0000-4000-8000-000000000004", "name": "Chowk Bazaar" },
    "dropoff_point": { "id": "61000000-0000-4000-8000-000000000002", "name": "NJP Railway Station" },
    "operator": { "name": "Himalayan Valley Travels" },
    "vehicle": { "name": "Swift Desire", "plate_no": "WB-73A-1001" },
    "seats": { "count": 3, "codes": ["1A", "2A", "2B"] },
    "fare_breakdown": {
      "currency": "INR",
      "items": [
        { "seat_code": "1A", "amount": 1600 },
        { "seat_code": "2A", "amount": 1750 },
        { "seat_code": "2B", "amount": 1600 }
      ],
      "total": 4950
    },
    "customer": { "name": "Asha Rao", "phone": "9845012345", "email": "asha@example.com" }
  }
}
```

`origin`/`destination` are the location names of the passenger's pickup and drop-off stops, and `departs_at`/`arrives_at` are the times at those stops (`null` when a stop has no time). `operator.name` is `null` if the operator has no name. Seat codes are returned in seat order. The fare is the seat fare for the exact pickup/drop-off stop pair; no taxes or fees are added.

**Errors:** `400` invalid body, duplicate seats, invalid stop order, or a boarding/drop-off point that is inactive, of the wrong type, or at the wrong location. `404` trip not found. `409` the trip is not scheduled, does not run on that date, has already departed, a seat is not bookable or already booked, or a fare is not configured. `405` for any method other than `POST`.

## Operator Profile

Requires a bearer token belonging to an active operator member. `GET` returns the operator profile; `POST` updates `display_name`, `phone`, and `upi_id` (email is read-only and comes from the auth account). Display name and phone are stored in `auth.users.raw_user_meta_data` (`display_name`, `phone`); UPI ID stays in `public.operators.upi_id`. `GET` is available to active members; `POST` requires the `operator.manage` permission.

**Method:** `GET` or `POST`

**Endpoint:** `https://<project>.supabase.co/functions/v1/operator-profile`

**POST body:**

```json
{
  "display_name": "Himalayan Valley Travels",
  "phone": "9845010001",
  "upi_id": "owner@bank"
}
```

**Response `200`:**

```json
{
  "operator": {
    "id": "20000000-0000-4000-8000-000000000001",
    "display_name": "Himalayan Valley Travels",
    "phone": "9845010001",
    "upi_id": "owner@bank",
    "status": "approved",
    "created_at": "2026-12-20T00:00:00.000Z",
    "email": "owner@example.com"
  }
}
```

## Operator Vehicles

All requests require the headers `apikey: <anon_key>` and `Authorization: Bearer <access_token>` for an active operator member whose role has the `vehicles.manage` permission. `vehicle_layout_id` must identify a row in `vehicle_layouts`; duplicate plate numbers within an operator are rejected. The vehicle's `seat_count` is derived from that layout.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles`

### Add a vehicle

**Method:** `POST`

```json
{
  "plate_no": "WB-73A-1002",
  "vehicle_layout_id": "<layout_uuid>"
}
```

**Response:** `{ "vehicle": { "id": "...", "operator_id": "...", "plate_no": "WB-73A-1002", "seat_count": 10, "vehicle_layout_id": "<layout_uuid>" } }`

### Update a vehicle

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?vehicle_id=<vehicle_uuid>`

Send `plate_no` and `vehicle_layout_id` in the JSON body. The response includes the selected `vehicle_layout_id` and derived `seat_count`.

### List an operator's vehicles

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?operator_id=<operator_uuid>`

**Response:** `{ "vehicles": [{ "id": "...", "operator_id": "...", "plate_no": "WB-73A-1002", "seat_count": 10, "vehicle_layout_id": "<layout_uuid>" }] }`

### Delete a vehicle

**Method:** `DELETE`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?vehicle_id=<vehicle_uuid>`

**Response:** `{ "deleted": true }`. A vehicle referenced by existing trips cannot be deleted.

**Take bookings on or off:** `PATCH https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?vehicle_id=<vehicle_uuid>&resource=bookings` with `{ "accepting_bookings": true }` or `false`. `true` sets the vehicle to `active`, so search can return it; `false` sets it to `approved`. Only an `approved` or `active` vehicle can change, and the change happens only if the status has not changed meanwhile. Returns `{ "vehicle": {...} }`. Other statuses return `409`: `draft` (submit for approval), `pending` (waiting for staff), `suspended` (contact support). Platform staff set the approval itself through the admin API.

## Admin Vehicle Layouts

All requests require a valid bearer token for an active platform member assigned the `Super Admin` role. Create and update requests use `multipart/form-data`; `seat_rows` is a JSON string containing rows of seat codes. `name` is required on create and can be updated with PATCH. Images accept JPEG, PNG, or WebP up to 5 MB each. `vehicle_image` and `seat_layout_image` are optional on create and update. Responses include `name` and public `vehicle_image_url` and `seat_layout_image_url` fields.

**Base endpoint:** `https://<project>.supabase.co/functions/v1/admin-vehicle-layouts`

- `GET` lists all layouts, including seat data and image URLs.
- `POST` creates a layout with `name`, `seat_count`, `seat_rows`, and optional `vehicle_image` / `seat_layout_image` file fields.
- `PATCH?layout_id=<layout_uuid>` updates supplied `name`, `seat_count`, `seat_rows`, and/or image file fields.
- `DELETE?layout_id=<layout_uuid>` deletes an unused layout and its uploaded images. Layouts referenced by vehicles cannot be deleted.

Images are stored in the public `vehicle-layout-images` bucket (JPEG, PNG or WebP, up to 5 MB each). Replacing an image on PATCH deletes the old file. When a layout has no vehicle photo, `vehicle_image_url` points at the default image `defaults/vehicle.jpg`.

**Default image setup:** the default must be uploaded once per environment, from a JPEG file:

```bash
SUPABASE_URL=<project url> SUPABASE_SERVICE_ROLE_KEY=<service role key> \
  node supabase/scripts/upload-default-vehicle-image.mjs <path-to-jpeg>
```

The service role key is read from the environment only and must never be committed.

## Admin Settings

All requests require a valid bearer token for an active platform member assigned the `Super Admin` role. Settings are operational values stored in `setting`. Each holds either a whole number (`int_value`, 1–120) or text (`text_value`), never both; the unused one is `null`.

- `GET /functions/v1/admin-settings` returns `{ "settings": [{ "key", "int_value", "text_value", "updated_at" }] }`.
- `POST /functions/v1/admin-settings` creates a setting with body `{ "key": "booking_hold_minutes", "int_value": 5 }` or `{ "key": "subscription_upi_id", "text_value": "wayo@okhdfcbank" }`. Duplicate keys return HTTP `409`.
- `PATCH /functions/v1/admin-settings?key=booking_hold_minutes` updates the value with body `{ "int_value": 7 }` (or `{ "text_value": "..." }`) and refreshes `updated_at`.

`key` must start with a lowercase letter and use lowercase letters, numbers, or underscores (max 64 characters). `booking_hold_minutes` controls how long customer seats are held while paying. `subscription_upi_id` is the UPI ID operators pay for vehicle subscriptions; its `text_value` must be a valid UPI ID (`name@bank`).

## Admin Vehicles

All requests require a valid bearer token for an active platform member assigned the `Super Admin` role. Admins can change vehicle status to `draft`, `pending`, `approved`, `active`, or `suspended`. Vehicle layout changes update `seat_count` from the selected layout. The vehicle must remain with its current operator.

**Base endpoint:** `https://<project>.supabase.co/functions/v1/admin-vehicles`

- `GET` lists all vehicles with operator names, plate numbers, status, seat counts, and layout IDs.
- `GET?resource=trips&vehicle_id=<vehicle_uuid>` returns a vehicle's trips, ordered stops with location names and times, and `trip_seat_fares` with readable journey legs and fares.
- `PATCH?vehicle_id=<vehicle_uuid>` updates any combination of `status`, `plate_no`, and `vehicle_layout_id`.

Example PATCH body:

```json
{
  "status": "approved",
  "plate_no": "WB-73A-1002",
  "vehicle_layout_id": "<layout_uuid>"
}
```

The response includes the updated vehicle. A layout change derives `seat_count` from the selected layout; a duplicate plate number for that operator returns HTTP `409`.

## Platform Admin Dashboard

`GET https://<project>.supabase.co/functions/v1/platform-admin-dashboard` requires an active platform Super Admin bearer token. It returns total operator, vehicle, and booking counts plus the latest eight records in each list.

The same endpoint supports server-paginated full records for the Operators, Vehicles, and Bookings admin sections. Set `resource` to `operators`, `vehicles`, or `bookings`; `page` defaults to `1` and `page_size` defaults to `10` (maximum `100`). The response includes `records`, `total`, `page`, `page_size`, and `total_pages`.

Booking records include a unique 8-character alphanumeric `booking_number` (the customer-facing booking reference; letters A-Z and digits 2-9, no look-alike characters), along with readable passenger, operator, route, schedule, vehicle, seat, pickup point, drop-off point, and payment details for the admin bookings view.

`location_points` stores reusable pickup/drop-off points under a broader `locations` row. Existing bookings may have null point IDs; new booking functions require `pickup_point_id` and `dropoff_point_id` and validate that they belong to the selected start/end stop locations and support the matching point type.

For paginated bookings, optional filters are `booking_number` (the 8-character booking reference, case-insensitive), `created_from` and `created_before` (ISO timestamps, with the upper bound exclusive), `service_date` (`YYYY-MM-DD`), and `payment_status` (`not_submitted`, `submitted`, `verified`, or `rejected`). Filters are applied before pagination and total counts.

Example: `GET /functions/v1/platform-admin-dashboard?resource=bookings&page=2&page_size=25`

## Platform Admin Accounts

To bootstrap the first Super Admin, create a user in Supabase Auth and insert that user's ID into `platform_members` with the platform `Super Admin` role. Subsequent platform users can sign in with their email and password.

### Sign in as a Platform User

`POST https://<project>.supabase.co/functions/v1/platform-user-login`

JSON body:

```json
{ "email": "admin@example.com", "password": "your-password" }
```

Returns the Supabase `access_token`, `refresh_token`, and expiry fields for use as the bearer session.

## Operator Trips

All requests require the headers `apikey: <anon_key>` and `Authorization: Bearer <access_token>` for an active operator member whose role has the `trips.manage` permission. Trip listing and creation are scoped to a vehicle; the operator is resolved from that vehicle. Updates and deletes are scoped to the trip's operator.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips`

Trips repeat weekly on `operating_days` (ISO weekdays, 1–7). Departure and arrival times come from the first and last trip stops. One-time trips (`operating_days: null`) can no longer be created; ones that already exist keep working and keep their type.

### Add a trip to a vehicle

**Method:** `POST`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips`

`operating_days` is optional and defaults to every day; `null` is rejected with `400`.

```json
{
  "vehicle_id": "40000000-0000-4000-8000-000000000001",
  "operating_days": [1, 3, 5],
  "time_zone": "Asia/Kolkata"
}
```

**Response:** HTTP `201` with the created trip, including `id`, `operator_id`, `vehicle_id`, `driver_user_id`, all schedule fields, and `time_zone`.

### List trips for a vehicle

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips?vehicle_id=<vehicle_uuid>`

**Response:** `{ "trips": [] }` (each trip object has the same fields returned by add).

### Update a trip

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips?trip_id=<trip_uuid>`

Send one or more editable trip fields in the JSON body; omitted fields remain unchanged. `vehicle_id` is omitted because the trip stays attached to its current vehicle. Sending `operating_days` for an existing one-time trip returns `409`.

```json
{
  "operating_days": [1, 2, 3, 4, 5],
  "time_zone": "Asia/Kolkata"
}
```

The response is `{ "trip": { ...updated trip fields } }`.

HTTP `409` is returned if the same vehicle already has a `draft` or `scheduled` trip on a shared day with the same departure time. Recurring trips get that time from their first stop, so a vehicle can have only one trip without stops per day; adding or changing a first stop can also return `409`. Cancelled and completed trips are ignored.

### Delete a trip

**Method:** `DELETE`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips?trip_id=<trip_uuid>`

**Response:** `{ "deleted": true }`. A trip referenced by existing bookings cannot be deleted (HTTP `409`).

Invalid request bodies return HTTP `400` with a `details` array of `{ "field", "message" }` validation errors.

## Operator Trip Stops

All requests require the headers `apikey: <anon_key>` and `Authorization: Bearer <access_token>` for an active operator member whose role has the `trips.manage` permission. Each request includes the vehicle and trip IDs, and the trip must belong to that vehicle. Stop times must match the trip schedule: recurring trips use `arrives_time`/`departs_time`; one-time trips use `arrives_at`/`departs_at`. A stop needs at least one of its times, and `departs_at` cannot be before `arrives_at` (`400`, with the field in `details`). A stop may have only an arrival or only a departure.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-stops`

### Add a stop

**Method:** `POST`

The function assigns the next `stop_order` automatically. Include all timing fields and set the fields for the other schedule type to `null`.

```json
{
  "vehicle_id": "40000000-0000-4000-8000-000000000001",
  "trip_id": "50000000-0000-4000-8000-000000000001",
  "location_id": "60000000-0000-4000-8000-000000000002",
  "arrives_at": null,
  "departs_at": null,
  "arrives_time": "06:30:00",
  "departs_time": "06:40:00"
}
```

**Response:** HTTP `201` with `{ "stop": { "id": "...", "trip_id": "...", "location_id": "...", "stop_order": 2, "arrives_at": null, "departs_at": null, "arrives_time": "06:30:00", "departs_time": "06:40:00" } }`.

### List trip stops

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-stops?vehicle_id=<vehicle_uuid>&trip_id=<trip_uuid>`

**Response:** `{ "stops": [] }` (stops are ordered by `stop_order`).

### Update a stop

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-stops?vehicle_id=<vehicle_uuid>&trip_id=<trip_uuid>&stop_id=<stop_uuid>`

Send `location_id`, `arrives_at`, `departs_at`, `arrives_time`, and `departs_time` in the JSON body. Stop order is fixed after creation. The response is `{ "stop": { "...": "updated stop fields" } }`.

### Delete a stop

**Method:** `DELETE`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-stops?vehicle_id=<vehicle_uuid>&trip_id=<trip_uuid>&stop_id=<stop_uuid>`

Only the final stop can be deleted, preserving existing stop orders. Delete stops in reverse order. A stop referenced by a booking cannot be deleted (HTTP `409`).

### Pickup and drop-off points of a stop

`GET` (list stops) also returns `points` on each stop: the active catalog points of its location, each `{ "id", "name", "selected" }`.

**Method:** `PUT`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-stops?vehicle_id=<vehicle_uuid>&trip_id=<trip_uuid>&stop_id=<stop_uuid>`

```json
{ "point_ids": ["<location_point_uuid>"] }
```

Replaces the stop's selection and returns `{ "saved": true }`. Requires `trips.manage`. A selected point is offered for both boarding and drop-off, whatever its catalog `point_type`. An empty list, or a selection whose points are all inactive, offers every active point of the location, filtered by `point_type`. `get-vehicle-seats`, `booking-summary` and `create-booking` apply the same rule. A point from another location returns `400`. A stop's location cannot change while a booking that is not cancelled boards or leaves there (`409`).

## Operator Trip Seat Fares

All requests require the headers `apikey: <anon_key>` and `Authorization: Bearer <access_token>` for an active operator member whose role has the `trips.manage` permission. Requests are scoped to a trip belonging to the supplied vehicle. Fares are direct prices for one passenger seat between a pickup and drop-off stop; `seat_code` must exist in that vehicle's layout and `to_stop_order` must be greater than `from_stop_order`.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-fares`

### Add a fare

**Method:** `POST`

Include `vehicle_id`, `trip_id`, and all fare fields in the JSON body. `price` must be non-negative and have at most two decimal places.
The sample uses the seeded trip and is illustrative; adding an already configured seat/stop pair returns HTTP `409`.

```json
{
  "vehicle_id": "40000000-0000-4000-8000-000000000001",
  "trip_id": "50000000-0000-4000-8000-000000000001",
  "from_stop_order": 1,
  "to_stop_order": 4,
  "seat_code": "2A",
  "price": 1750.00
}
```

**Response:** HTTP `201` with `{ "fare": { "trip_id": "...", "from_stop_order": 1, "to_stop_order": 4, "seat_code": "2A", "price": 1750.00 } }`.

### List fares for a trip

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-fares?vehicle_id=<vehicle_uuid>&trip_id=<trip_uuid>`

**Response:** one entry for every pickup/drop-off stop pair on the trip, ordered by pickup stop and drop-off stop. Each entry lists every passenger seat in `seats`, ordered by seat code. `price` is `null` when no fare has been set; use `POST` to set it, and `PATCH` once it exists. A trip with fewer than two stops returns `{ "fares": [] }`.

```json
{
  "fares": [
    {
      "from_stop_order": 1,
      "to_stop_order": 2,
      "seats": [
        { "seat_code": "2A", "price": 600.00 },
        { "seat_code": "2B", "price": null }
      ]
    }
  ]
}
```

### Update a fare

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-fares?vehicle_id=<vehicle_uuid>&trip_id=<trip_uuid>&from_stop_order=1&to_stop_order=4&seat_code=2A`

Send the new price in the JSON body: `{ "price": 1800.00 }`. The response contains the updated fare in a `fare` object.

### Delete a fare

**Method:** `DELETE`

Use the same query parameters as update.

**Response:** `{ "deleted": true }`.

## Operator Vehicle Bookings

All requests require the headers `apikey: <anon_key>` and `Authorization: Bearer <access_token>`. `GET` requires the `bookings.view` permission; payment review `PATCH` requires `bookings.payment_review`. Booking results are limited to the supplied vehicle and to bookings whose payment is awaiting review (`payment_status` is `submitted`) or was verified (`verified`, shown as confirmed or cancelled after payment). Rejected and unpaid bookings are left out of lists and return `404` by ID. List requests return up to 100 most recently created bookings per page, with passenger, trip, pickup/drop-off, payment, and seat details.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicle-bookings`

### List bookings for a vehicle

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicle-bookings?vehicle_id=<vehicle_uuid>&limit=50&offset=0`

`limit` is optional (default `50`, maximum `100`); `offset` is optional (default `0`).

Optional filters, all combinable:

- `state`: `review` (awaiting payment review), `confirmed` (payment verified, booking confirmed) or `cancelled` (payment verified, booking cancelled). Omit it to get all three.
- `from` and `to`: travel dates as `YYYY-MM-DD`, inclusive. `from` must not be after `to`.

Invalid filter values return `400`. `total` counts every matching booking, so `limit=1` gives a count.

**Response:**

```json
{
  "bookings": [
    {
      "id": "80000000-0000-4000-8000-000000000001",
      "booking_number": "7K3M9Q2X",
      "trip_id": "50000000-0000-4000-8000-000000000001",
      "operator_id": "20000000-0000-4000-8000-000000000001",
      "service_date": "2026-12-10",
      "booked_by": "10000000-0000-4000-8000-000000000001",
      "agent_id": null,
      "channel": "operator_staff",
      "status": "confirmed",
      "total_amount": 1200,
      "payment_status": "submitted",
      "upi_transaction_id": "123456789012",
      "expires_at": null,
      "created_at": "2026-12-08T12:00:00+05:30",
      "trip": {
        "id": "50000000-0000-4000-8000-000000000001",
        "vehicle_id": "40000000-0000-4000-8000-000000000001",
        "created_at": "2026-12-01T12:00:00+05:30",
        "updated_at": "2026-12-01T12:00:00+05:30",
        "time_zone": "Asia/Kolkata"
      },
      "customer": { "id": "90000000-0000-4000-8000-000000000001", "name": "Sample Seat Layout Booking", "phone": null, "email": null },
      "pickup": { "id": "70000000-0000-4000-8000-000000000002", "stop_order": 2, "location": { "name": "Ghoom Station" } },
      "dropoff": { "id": "70000000-0000-4000-8000-000000000004", "stop_order": 4, "location": { "name": "Siliguri" } },
      "seats": [
        { "seat_code": "2A", "segment_no": 2, "active": true },
        { "seat_code": "2A", "segment_no": 3, "active": true }
      ]
    }
  ],
  "total": 1,
  "pagination": { "limit": 50, "offset": 0 }
}
```

Each seat entry represents a reserved route segment; the same seat can appear on multiple segments.

### View a booking

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicle-bookings?vehicle_id=<vehicle_uuid>&booking_id=<booking_uuid>`

The response contains `{ "booking": ... }` with the same booking object shape shown in the list response. A booking that does not belong to the vehicle returns HTTP `404`.

### Confirm or reject a submitted payment

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicle-bookings?vehicle_id=<vehicle_uuid>&booking_id=<booking_uuid>`

**Request:**

```json
{ "payment_decision": "confirm" }
```

Use `confirm` to change `payment_status` from `submitted` to `verified`, or `reject` to change it to `rejected`. Only submitted payments can be reviewed; repeated or stale decisions return HTTP `409`. The response is `{ "booking": { "id": "...", "payment_status": "verified" } }`. The decision is recorded in the audit log.

## Create Booking

The booking is linked to a customer account found or created by `customer_email`; see Customer accounts in `Developer_Readme.md`. Request and response are unchanged.

**Method:** `POST`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/create-booking`

**Request:**

```json
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "upi_transaction_id": "123456789012"
}
```

**Response**

```json 
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "booking_status": "confirmed",
    "payment_status": "submitted"
}
```

## Submit Booking Payment

**Method:** `POST`

**Endpoint:** https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/submit-booking-payment

**Request:**
```json
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "upi_transaction_id": "123456789012"
}
```

**Response**
```json
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "booking_number": "7K3M9Q2X",
    "booking_status": "confirmed",
    "payment_status": "submitted"
}
```

## Booking Payment

Returns the UPI payment request for a held guest booking: the amount to pay (the booking's stored total), the operator's UPI ID, a `upi://pay` URI and a QR code of that URI as an SVG document. Nothing is written. Fails with 409 once the seat hold has expired or the booking is no longer awaiting payment.

**Method:** `GET`

**Endpoint:** https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/booking-payment?booking_id=2bba7587-d2dd-49e2-b0b3-58b75d0b69f1

**Response**
```json
{
    "booking_id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "amount": "1200.00",
    "currency": "INR",
    "payee_name": "Operator Owner Name",
    "upi_id": "operator@okaxis",
    "upi_uri": "upi://pay?pa=operator%40okaxis&pn=Operator%20Owner%20Name&am=1200.00&cu=INR&tn=WAYO%20booking%207K3M9Q2X&tr=WAYO7K3M9Q2X",
    "qr_svg": "<svg ...>...</svg>",
    "expires_at": "2026-12-20T09:10:00.000Z"
}
```

## Find Booking

Public and read-only. Looks up a booking by its customer-facing 8-character booking reference (case-insensitive; excludes look-alike characters 0, O, 1 and I). Returns the booking status, payment status, trip, seats, pickup/drop-off point, operator, vehicle and total. No customer name, phone or email is returned. Responses are sent with `Cache-Control: no-store`.

**Method:** `GET`

**Endpoint:** `https://<project>.supabase.co/functions/v1/find-booking?reference=7K3M9Q2X`

**Response `200`:**

```json
{
  "booking": {
    "id": "2bba7587-d2dd-49e2-b0b3-58b75d0b69f1",
    "booking_number": "7K3M9Q2X",
    "status": "confirmed",
    "payment_status": "submitted",
    "total_amount": 1200,
    "service_date": "2027-01-04",
    "trip": {
      "trip_id": "50000000-0000-4000-8000-000000000001",
      "origin": "Darjeeling",
      "destination": "Siliguri",
      "departs_at": "2027-01-04T00:30:00.000Z",
      "arrives_at": "2027-01-04T05:00:00.000Z",
      "duration_minutes": 270,
      "operator": { "name": "Himalayan Valley Travels" },
      "vehicle": { "name": "Swift Desire", "plate_no": "WB-73A-1001" }
    },
    "seats": { "count": 1, "codes": ["2A"] },
    "pickup_point": { "id": "61000000-0000-4000-8000-000000000004", "name": "Chowk Bazaar" },
    "dropoff_point": { "id": "61000000-0000-4000-8000-000000000002", "name": "NJP Railway Station" },
    "payment": {
      "transaction_id": "123456789012"
    }
  }
}
```

**Errors:** `400` missing or invalid booking reference. `404` booking not found. `405` for any method other than `GET`. `500` unexpected lookup failure.

## Operator Trip Stops
```

## Admin Subscription Plans

All requests require a valid bearer token for an active platform member assigned the `Super Admin` role. A plan's payable `price` is `base_price` less `discount_percent`, rounded to whole rupees and computed by the database. A `price` of `0` is a free plan.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/admin-subscription-plans`

- `GET` returns `{ "plans": [{ "id", "name", "months", "base_price", "discount_percent", "price", "is_active", "created_at", "updated_at" }] }`, ordered by `months`.
- `POST` creates a plan: `{ "name": "12 months", "months": 12, "base_price": 6000, "discount_percent": 8.33, "is_active": true }`. `discount_percent` defaults to `0` and `is_active` to `true`. Returns `201` with `{ "plan": {...} }`. A second plan with the same `months` returns `409`.
- `PATCH ?plan_id=<uuid>` changes any of those fields. Changing a plan never changes subscriptions already bought: they keep the name, months, discount and amount they were bought at.
- `DELETE ?plan_id=<uuid>` returns `{ "deleted": true }`. A plan that has subscriptions returns `409`; set `is_active` to `false` instead.

`months` is 1–60, `base_price` 0–1,000,000, `discount_percent` 0–100.

## Operator Vehicle Subscriptions

Requires the same caller as Operator Vehicles (an active operator member with `vehicles.manage`). The flow mirrors seat booking: choose a plan, pay by UPI QR, submit the UTR, and an administrator confirms it.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicle-subscriptions`

1. `GET ?resource=plans` returns `{ "plans": [{ "id", "name", "months", "base_price", "discount_percent", "price" }] }`: the active plans.
2. `POST` with `{ "vehicle_id": "<uuid>", "plan_id": "<uuid>" }` returns `201` `{ "subscription": {...} }`. The amount comes from the plan, never from the request. A paid plan starts as `pending_payment`; choosing again replaces an earlier unpaid choice. A free plan (price 0) is `active` at once, and may be used only once per vehicle (`409` after that). While a vehicle has a running subscription, only a plan with **more months** is accepted (`409` otherwise); while a payment is under review, `POST` returns `409`. The payment step and UTR submission apply the same checks.
3. `GET ?resource=payment&subscription_id=<uuid>` returns `{ "subscription_id", "plan_name", "months", "plate_no", "amount", "currency": "INR", "payee_name", "upi_id", "upi_uri", "qr_svg" }`. `409` if the subscription is not awaiting payment, or if no valid `subscription_upi_id` is set. The response is `no-store`.
4. `PATCH ?subscription_id=<uuid>` with `{ "upi_transaction_id": "<UTR>" }` (6–64 letters, numbers, `/` or `-`) moves it to `payment_submitted`. A UTR already used returns `409`.
5. `GET` (optionally `?vehicle_id=<uuid>`) lists the operator's subscriptions: `{ "subscriptions": [{ "id", "vehicle_id", "plan_id", "plan_name", "months", "discount_percent", "amount", "status", "payment_submitted_at", "starts_at", "ends_at", "created_at" }] }`.

`status` is one of `pending_payment`, `payment_submitted`, `active`, `rejected`, `expired`, `cancelled`.

## Admin Vehicle Subscriptions

Super Admin only. **Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/admin-vehicle-subscriptions`

- `GET` (optionally `?status=payment_submitted`) returns up to 500 subscriptions, newest first, each with `plate_no`, `operator_name` and `upi_transaction_id` added.
- `PATCH ?subscription_id=<uuid>` with `{ "decision": "confirm" }` activates it, or `{ "decision": "reject" }` rejects it. Only a `payment_submitted` subscription can be reviewed (`409` otherwise).
