# Deploy your POST function:
```
    npx supabase functions deploy search-available-routes --use-api
    npx supabase functions deploy operator-vehicles --use-api
    supabase functions deploy
    supabase functions list
    kill -9 $(lsof -t -i :4321)
    
```

supabase functions delete create-booking

# Push seed data to Supabase Cloud
```
npx supabase db push --dry-run --remote
npx supabase db push --include-seed --remote
```

supabase migration up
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


# Seat release (unpaid holds)

A customer booking holds its seats while the customer pays. If no payment is submitted before the hold ends, the seats are released automatically.

## How it works

1. `book_guest_seats` / `book_seats` create a `pending` booking with `payment_status = 'not_submitted'` and `expires_at = now() + booking_hold_interval()`. Its `booking_seats` rows are `active`, which blocks those seats for the booked segments of that service date.
2. Submitting a UPI reference in time (`submit-booking-payment`) sets the booking to `confirmed` / `submitted` and clears `expires_at`. It can no longer expire.
3. A `pg_cron` job, `release-expired-bookings`, runs every minute and calls `release_expired_bookings()`. For each booking that is `pending`, `not_submitted` and past `expires_at` it:
   - sets the booking to `cancelled` (`expires_at` is kept as a record),
   - sets its `booking_seats` to `active = false`, so the seats can be booked again,
   - writes a `booking.hold_expired` row to `audit_log`.
4. `booking-payment` and `submit-booking-payment` answer a late customer with a "hold expired" error, before and after the job has run.

Seats come free **within one minute** after the hold ends, not to the second. Payment is refused from the exact expiry moment.

Confirmed bookings (including operator and agent bookings, which have no `expires_at`) and submitted payments are never released. Rejecting a submitted payment does not release seats; that is not part of this feature.

## Time zones

`expires_at` is `timestamptz` and is compared with `now()`. Both are absolute instants, so expiry does not depend on the database, server, browser or trip time zone. The trip's `time_zone` only decides when a departure happens. To read an expiry in Indian time:

```sql
select booking_number, expires_at at time zone 'Asia/Kolkata' from bookings where status = 'pending';
```

## Changing the hold length

No migration needed (1 to 120 minutes, default 10). Applies to new holds only.

```sql
update setting set int_value = 15 where key = 'booking_hold_minutes';
```

## Checking and troubleshooting

```sql
select jobname, schedule, active from cron.job;
select status, return_message, start_time from cron.job_run_details order by start_time desc limit 5;
select public.release_expired_bookings();  -- run once by hand
```

`cron.job_run_details` gains a row per run and is not cleaned automatically. Delete old rows from time to time:

```sql
delete from cron.job_run_details where end_time < now() - interval '7 days';
```

## Deploy

```sh
npx supabase db push
npx supabase functions deploy booking-payment submit-booking-payment
```

Schema source: `supabase/schemas/release_expired_bookings.sql`. Migration: `supabase/migrations/20261226100000_release_expired_holds.sql`. The first run releases every hold that is already expired.
