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
      "trip_origin": "Darjeeling",
      "trip_destination": "Siliguri",
      "trip_departs_at": "2026-12-06T00:30:00+00:00",
      "trip_arrives_at": "2026-12-06T05:00:00+00:00",
      "from_stop_order": 1,
      "to_stop_order": 4,
      "travel_date": "2026-12-06",
      "travel_time_minutes": 270,
      "available_seat_count": 4
    }
  ]
}
```

## Get Vehicle Seats

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/get-vehicle-seats?vehicle_id=40000000-0000-4000-8000-000000000001&trip_id=50000000-0000-4000-8000-000000000001&from_stop_order=1&to_stop_order=4&travel_date=2026-12-06`

The response includes vehicle and seat-layout details, stop IDs and location names for the selected segment, available seat statuses, and active `pickup_points` for the origin and `dropoff_points` for the destination. Pickup results include only `pickup`/`both` points; drop-off results include only `dropoff`/`both` points. Each option includes its ID and passenger-facing name.

```json
{
  "vehicle": {
    "trip_id": "50000000-0000-4000-8000-000000000001",
    "vehicle_id": "40000000-0000-4000-8000-000000000001",
    "vehicle_name": "Standard 5-seater",
    "plate_no": "WB-73A-1001",
    "seat_count": 5,
    "seat_rows": [["A1", "A2"]],
    "vehicle_image_url": "https://example.supabase.co/storage/v1/object/public/vehicle-layout-images/vehicle.webp",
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

## Admin Vehicle Layouts

All requests require a valid bearer token for an active platform member assigned the `Super Admin` role. Create and update requests use `multipart/form-data`; `seat_rows` is a JSON string containing rows of seat codes. `name` is required on create and can be updated with PATCH. Images accept JPEG, PNG, or WebP up to 5 MB each. `vehicle_image` and `seat_layout_image` are optional on create and update. Responses include `name` and public `vehicle_image_url` and `seat_layout_image_url` fields.

**Base endpoint:** `https://<project>.supabase.co/functions/v1/admin-vehicle-layouts`

- `GET` lists all layouts, including seat data and image URLs.
- `POST` creates a layout with `name`, `seat_count`, `seat_rows`, and optional `vehicle_image` / `seat_layout_image` file fields.
- `PATCH?layout_id=<layout_uuid>` updates supplied `name`, `seat_count`, `seat_rows`, and/or image file fields.
- `DELETE?layout_id=<layout_uuid>` deletes an unused layout and its uploaded images. Layouts referenced by vehicles cannot be deleted.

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

Booking records include a unique sequence-backed `booking_number`, along with readable passenger, operator, route, schedule, vehicle, seat, pickup point, drop-off point, and payment details for the admin bookings view.

`location_points` stores reusable pickup/drop-off points under a broader `locations` row. Existing bookings may have null point IDs; new booking functions require `pickup_point_id` and `dropoff_point_id` and validate that they belong to the selected start/end stop locations and support the matching point type.

For paginated bookings, optional filters are `booking_number` (numeric or `RB-` prefixed booking number), `created_from` and `created_before` (ISO timestamps, with the upper bound exclusive), `service_date` (`YYYY-MM-DD`), and `payment_status` (`not_submitted`, `submitted`, `verified`, or `rejected`). Filters are applied before pagination and total counts.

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

Trip requests include `time_zone`. Provide one of these schedule forms:

- One-time trip: `departs_at` and `arrives_at` as timestamps; set `operating_days` to `null`.
- Recurring trip: `operating_days` (ISO weekdays, 1–7); set `departs_at` and `arrives_at` to `null`. Departure and arrival times come from the first and last trip stops.

### Add a trip to a vehicle

**Method:** `POST`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips`

Complete request body for a one-time trip (includes every accepted field):

```json
{
  "vehicle_id": "40000000-0000-4000-8000-000000000001",
  "departs_at": "2026-12-08T00:30:00+00:00",
  "arrives_at": "2026-12-08T05:00:00+00:00",
  "operating_days": null,
  "time_zone": "Asia/Kolkata"
}
```

Complete request body for a recurring trip (replace `vehicle_id` with an ID from your project):

```json
{
  "vehicle_id": "40000000-0000-4000-8000-000000000001",
  "departs_at": null,
  "arrives_at": null,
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

Send one or more editable trip fields in the JSON body; omitted fields remain unchanged. `vehicle_id` is omitted because the trip stays attached to its current vehicle. Schedule changes must leave the trip with a valid one-time or recurring schedule.

```json
{
  "departs_at": "2026-12-08T00:30:00+00:00",
  "arrives_at": "2026-12-08T05:00:00+00:00",
  "operating_days": null,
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

All requests require the headers `apikey: <anon_key>` and `Authorization: Bearer <access_token>` for an active operator member whose role has the `trips.manage` permission. Each request includes the vehicle and trip IDs, and the trip must belong to that vehicle. Stop times must match the trip schedule: recurring trips use `arrives_time`/`departs_time`; one-time trips use `arrives_at`/`departs_at`.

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

All requests require the headers `apikey: <anon_key>` and `Authorization: Bearer <access_token>`. `GET` requires the `bookings.view` permission; payment review `PATCH` requires `bookings.payment_review`. Booking results are limited to the supplied vehicle. List requests return up to 100 most recently created bookings per page, with passenger, trip, pickup/drop-off, payment, and seat details.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicle-bookings`

### List bookings for a vehicle

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicle-bookings?vehicle_id=<vehicle_uuid>&limit=50&offset=0`

`limit` is optional (default `50`, maximum `100`); `offset` is optional (default `0`).

**Response:**

```json
{
  "bookings": [
    {
      "id": "80000000-0000-4000-8000-000000000001",
      "booking_number": 10001,
      "trip_id": "50000000-0000-4000-8000-000000000001",
      "operator_id": "20000000-0000-4000-8000-000000000001",
      "service_date": "2026-12-10",
      "booked_by": "10000000-0000-4000-8000-000000000001",
      "agent_id": null,
      "channel": "operator_staff",
      "status": "confirmed",
      "total_amount": 1200,
      "payment_status": "not_submitted",
      "upi_transaction_id": null,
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
    "booking_status": "confirmed",
    "payment_status": "submitted"
}
```
