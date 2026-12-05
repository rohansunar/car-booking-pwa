# Deploy your POST function:
```
    npx supabase functions deploy search-available-routes --use-api
```

# Push seed data to Supabase Cloud
```
npx supabase db push --dry-run --remote
npx supabase db push --include-seed --remote
```

/* To invoke locally:

  1. Run `supabase start` (see: https://supabase.com/docs/reference/cli/supabase-start)
  2. Make an HTTP request:

*/

Local: from car-seat-booking, run supabase migration up --local.
Linked project: run supabase db push

local DB
http://127.0.0.1:54323/project/default

# Seed and search the local route demo

`supabase db reset` runs `supabase/seeds/*.sql`. The route seed creates a local demo owner if needed, then inserts a scheduled Darjeeling → Siliguri trip departing two days after reset (Asia/Kolkata).

After `supabase start` and `supabase db reset`, post this request to the local Edge Function:

```sh
curl --location --request POST 'http://127.0.0.1:54321/functions/v1/search-available-routes' \
  --header 'Content-Type: application/json' \
  --data "{\"from\":\"Darjeeling\",\"to\":\"Siliguri\",\"travelDate\":\"$(TZ=Asia/Kolkata date -d '+2 days' +%F)\",\"minSeats\":1,\"timeZone\":\"Asia/Kolkata\"}"
```

The function is configured with `verify_jwt = false`, so no bearer token is required for this local request. To see the seeded rows in Studio, open **Table Editor** at http://127.0.0.1:54323 and select the `public` schema.

Trips can run on selected ISO weekdays (`operating_days`: Monday `1` through Sunday `7`) and store local departure/arrival times with an IANA `time_zone`. Daily service uses all seven days. Such recurring trip rows do not store a fixed departure date; search still requires `travelDate` and `minSeats`. Booking rows store `service_date`, so seat reservations only block that particular occurrence. The reset sample trip runs daily and includes a sample booking two days ahead.

The `search-available-routes` Edge Function validates the request and makes one RPC call to `search_available_routes`. The SQL is split into three pieces: `search_route_stop_pairs` joins trips to valid pickup/dropoff rows in `trip_stops`; `search_route_available_seats` counts unreserved seats over that stop range; and `search_available_routes` uses the `route_options`, `scheduled_routes`, and `route_inventory` CTEs to match input, apply date rules, and assemble results. Each result reports the matched stop names and orders, service date, and segment travel time.

For debugging, inspect candidate stops with `select * from public.search_route_stop_pairs where lower(trip_origin) like '%darjeeling%' limit 20;`. Then call `search_available_routes` with the same `from`, `to`, date, seat count, and timezone as the Edge Function request. The CTE comments describe which filter to inspect if a candidate disappears.

Apply database migrations before deploying the Edge Function. Use `supabase migration up --local` for a running local database or `supabase db push` for a linked database; the booking RPC migration reloads PostgREST's schema cache so the function is immediately discoverable. `migration up` applies pending migrations without resetting local data.

# Get one vehicle's seat layout

The `get-vehicle-seats` Edge Function returns the configured seat rows and booking status for one segment of the selected trip. Status is per segment because a seat can be reused after a passenger exits.

```sh
curl --get 'http://127.0.0.1:54321/functions/v1/get-vehicle-seats' \
  --data-urlencode 'vehicle_id=40000000-0000-4000-8000-000000000001' \
  --data-urlencode 'trip_id=50000000-0000-4000-8000-000000000001' \
  --data-urlencode "travel_date=$(TZ=Asia/Kolkata date -d '+2 days' +%F)" \
  --data-urlencode 'from_stop_order=1' \
  --data-urlencode 'to_stop_order=2'
```

The response contains the physical `seat_rows` and a consolidated `seats` array. Each seat includes `booked` and `total_price`; price is the directly configured fare for the exact stop pair, not a sum of adjacent-leg fares. It is `null` if no fare is configured. The reset seed reserves seat `2A` from stop 2 to stop 4, so it remains available for stop 1→2 and is booked for stop 1→4.

# Booking flow APIs

`create-booking` accepts guest requests without a user JWT; it still needs the project's publishable key as `apikey`. Apply database migrations before using the endpoints.

## Submit a booking

Post the chosen trip occurrence, pickup and drop-off stop IDs, seat codes from `get-vehicle-seats`, and the lead customer's details to `create-booking`:

```sh
curl --location --request POST 'http://127.0.0.1:54321/functions/v1/create-booking' \
  --header 'Content-Type: application/json' \
  --header "apikey: $SUPABASE_PUBLISHABLE_KEY" \
  --data '{
    "trip_id": "50000000-0000-4000-8000-000000000001",
    "pickup_stop_id": "60000000-0000-4000-8000-000000000001",
    "dropoff_stop_id": "60000000-0000-4000-8000-000000000003",
    "travel_date": "2026-12-06",
    "seat_codes": ["1A", "1B"],
    "customer_name": "Sample Customer",
    "customer_phone": "+911234567890",
    "customer_email": "sample@example.com"
  }'
```

A successful guest response includes `booking_id`, `status`, `payment_status`, and `total_amount`. Guest bookings start as `pending` and hold the selected seats for 10 minutes. The database rechecks seat availability and fare configuration in one transaction, so a seat taken after it was displayed cannot be booked twice. Invalid input returns `400`, a seat/route conflict returns `409`, and unexpected failures return `500`.

## Submit UPI transaction ID

After booking creation, submit the returned `booking_id` and the UPI transaction ID to `submit-booking-payment`. This endpoint does not require a user JWT:

```sh
curl --location --request POST 'http://127.0.0.1:54321/functions/v1/submit-booking-payment' \
  --header 'Content-Type: application/json' \
  --header "apikey: $SUPABASE_PUBLISHABLE_KEY" \
  --data '{
    "booking_id": "70000000-0000-4000-8000-000000000001",
    "upi_transaction_id": "123456789012"
  }'
```

On successful submission, the booking becomes `confirmed` and the response reports `payment_status: "submitted"`. The UPI transaction ID must be unique. The database accepts the customer's reference; without a payment gateway it cannot verify that funds arrived, so `submitted` must not be treated as `verified`. Expired holds and duplicate transaction IDs are rejected.

Customer name, phone, and email are stored once in `customers`; a booking references that customer. The booking function reuses a record when the normalized phone or email matches, and rejects contact details that match two different customer records.
