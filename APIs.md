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

## Operator Vehicles

All requests require `Authorization: Bearer <access_token>` for an active operator member whose role has the `vehicles.manage` permission. `seat_count` must match a row in `vehicle_layouts`; duplicate plate numbers within an operator are rejected.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles`

### Add a vehicle

**Method:** `POST`

```json
{
  "plate_no": "WB-73A-1002",
  "seat_count": 10
}
```

**Response:** `{ "vehicle": { "id": "...", "operator_id": "...", "plate_no": "WB-73A-1002", "seat_count": 10 } }`

### Update a vehicle

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?vehicle_id=<vehicle_uuid>`

Send `plate_no` and `seat_count` in the JSON body. The response is `{ "vehicle": { "id": "...", "operator_id": "...", "plate_no": "...", "seat_count": 10 } }`.

### List an operator's vehicles

**Method:** `GET`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?operator_id=<operator_uuid>`

**Response:** `{ "vehicles": [{ "id": "...", "operator_id": "...", "plate_no": "WB-73A-1002", "seat_count": 10 }] }`

### Delete a vehicle

**Method:** `DELETE`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-vehicles?vehicle_id=<vehicle_uuid>`

**Response:** `{ "deleted": true }`. A vehicle referenced by existing trips cannot be deleted.

## Operator Trips

All requests require `Authorization: Bearer <access_token>` for an active operator member whose role has the `trips.manage` permission. Trip listing and creation are scoped to a vehicle; the operator is resolved from that vehicle. Updates and deletes are scoped to the trip's operator.

**Base endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips`

Trip requests include `origin`, `destination`, `time_zone`, `status`, and `driver_user_id` (use `null` when no driver is assigned). Provide one of these schedule forms:

- One-time trip: `departs_at` and `arrives_at` as timestamps; set `departure_time`, `arrival_time`, and `operating_days` to `null`.
- Recurring trip: `departure_time`, `arrival_time`, and `operating_days` (ISO weekdays, 1–7); set `departs_at` and `arrives_at` to `null`. `service_start_date` and `service_end_date` are optional dates for recurring trips.

`status` accepts `draft`, `scheduled`, `completed`, or `cancelled`.

### Add a trip to a vehicle

**Method:** `POST`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips`

Complete request body for a one-time trip (includes every accepted field):

```json
{
  "vehicle_id": "40000000-0000-4000-8000-000000000001",
  "origin": "Darjeeling",
  "destination": "Siliguri",
  "departs_at": "2026-12-08T00:30:00+00:00",
  "arrives_at": "2026-12-08T05:00:00+00:00",
  "departure_time": null,
  "arrival_time": null,
  "operating_days": null,
  "service_start_date": null,
  "service_end_date": null,
  "time_zone": "Asia/Kolkata",
  "status": "scheduled",
  "driver_user_id": null
}
```

Complete request body for a recurring trip (replace `vehicle_id` and `driver_user_id` with IDs from your project):

```json
{
  "vehicle_id": "40000000-0000-4000-8000-000000000001",
  "origin": "Darjeeling",
  "destination": "Siliguri",
  "departs_at": null,
  "arrives_at": null,
  "departure_time": "06:00:00",
  "arrival_time": "10:30:00",
  "operating_days": [1, 3, 5],
  "service_start_date": "2026-12-08",
  "service_end_date": "2027-03-31",
  "time_zone": "Asia/Kolkata",
  "status": "scheduled",
  "driver_user_id": "30000000-0000-4000-8000-000000000001"
}
```

**Response:** HTTP `201` with the created trip, including `id`, `operator_id`, `vehicle_id`, `driver_user_id`, all schedule fields, `origin`, `destination`, `time_zone`, and `status`.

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
  "origin": "Darjeeling",
  "destination": "Siliguri",
  "departs_at": "2026-12-08T00:30:00+00:00",
  "arrives_at": "2026-12-08T05:00:00+00:00",
  "departure_time": null,
  "arrival_time": null,
  "operating_days": null,
  "service_start_date": null,
  "service_end_date": null,
  "time_zone": "Asia/Kolkata",
  "status": "scheduled",
  "driver_user_id": null
}
```

The response is `{ "trip": { ...updated trip fields } }`.

### Delete a trip

**Method:** `DELETE`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trips?trip_id=<trip_uuid>`

**Response:** `{ "deleted": true }`. A trip referenced by existing bookings cannot be deleted (HTTP `409`).

Invalid request bodies return HTTP `400` with a `details` array of `{ "field", "message" }` validation errors.

## Operator Trip Stops

All requests require `Authorization: Bearer <access_token>` for an active operator member whose role has the `trips.manage` permission. Each request includes the vehicle and trip IDs, and the trip must belong to that vehicle. Stop times must match the trip schedule: recurring trips use `arrives_time`/`departs_time`; one-time trips use `arrives_at`/`departs_at`.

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

Only the final stop can be deleted, preserving existing stop orders and segments. Delete stops in reverse order. A stop referenced by a booking cannot be deleted (HTTP `409`).

## Operator Trip Seat Fares

All requests require `Authorization: Bearer <access_token>` for an active operator member whose role has the `trips.manage` permission. Requests are scoped to a trip belonging to the supplied vehicle. Fares are direct prices for one passenger seat between a pickup and drop-off stop; `seat_code` must exist in that vehicle's layout and `to_stop_order` must be greater than `from_stop_order`.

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

**Response:** `{ "fares": [] }` (ordered by pickup stop, drop-off stop, and seat code).

### Update a fare

**Method:** `PATCH`

**Endpoint:** `https://ebfunimhaflkhyjdaysp.supabase.co/functions/v1/operator-trip-fares?vehicle_id=<vehicle_uuid>&trip_id=<trip_uuid>&from_stop_order=1&to_stop_order=4&seat_code=2A`

Send the new price in the JSON body: `{ "price": 1800.00 }`. The response contains the updated fare in a `fare` object.

### Delete a fare

**Method:** `DELETE`

Use the same query parameters as update.

**Response:** `{ "deleted": true }`.

## Operator Vehicle Bookings

All requests require `Authorization: Bearer <access_token>` for an active operator member whose role has the `bookings.view` permission. Booking results are limited to the supplied vehicle. List requests return up to 100 most recently created bookings per page, with passenger, trip, pickup/drop-off, payment, and seat details.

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
        "origin": "Darjeeling",
        "destination": "Siliguri",
        "departs_at": null,
        "arrives_at": null,
        "departure_time": "06:00:00",
        "arrival_time": "10:30:00",
        "time_zone": "Asia/Kolkata"
      },
      "customer": { "id": "90000000-0000-4000-8000-000000000001", "name": "Sample Seat Layout Booking", "phone": null, "email": null },
      "pickup": { "id": "70000000-0000-4000-8000-000000000002", "stop_order": 2, "location": { "name": "Ghoom Station", "city": "Ghoom" } },
      "dropoff": { "id": "70000000-0000-4000-8000-000000000004", "stop_order": 4, "location": { "name": "Siliguri", "city": "Siliguri" } },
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
