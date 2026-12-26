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


# Vehicle subscriptions

An operator pays a subscription for each vehicle. Plans are managed by admins; payment follows the seat-booking pattern.

## How it works

1. The operator adds a vehicle (`operator-vehicles`), then picks a plan in the app (`operator-vehicle-subscriptions`). A `vehicle_subscriptions` row is created in `pending_payment`, **copying the plan's name, months, discount and price**, so later plan edits never change what was bought.
2. A **free plan** (price 0) is activated immediately by `activate_vehicle_subscription()`. It can be used once per vehicle, so free months cannot be chained.
3. A **paid plan** shows a UPI QR (`?resource=payment`) for the amount, built from the `subscription_upi_id` setting. The operator pays, then submits the UTR: the subscription becomes `payment_submitted`.
4. A Super Admin confirms or rejects it in the admin panel (Subscriptions). Confirming calls `activate_vehicle_subscription()`: status `active`, `starts_at` = now, or the end of the vehicle's current paid period if that is later (a renewal queues behind it), `ends_at` = start + `months`.
5. A `pg_cron` job, `expire-vehicle-subscriptions`, runs at minute 5 of every hour and sets `active` subscriptions past `ends_at` to `expired`.

A running subscription can only be **upgraded** to a longer plan: the same length or shorter is refused, as is any new purchase while a payment is under review. After it expires, any plan can be chosen. There is no proration: the upgrade is charged in full and queues behind the current period.

Subscriptions are recorded and tracked only: **nothing yet blocks a vehicle without an active subscription from being searched or booked.** Add that rule where it should apply (vehicle status, `search_available_routes`, or booking) once the policy is decided.

## Plans and prices

`subscription_plans.price` is generated: `round(base_price * (100 - discount_percent) / 100)`. The starting plans (migration `20261228100000`) use a **placeholder** full price of 500 per month. Set the real prices in the admin panel:

| Plan | Months | Full price | Discount | Price |
|---|---|---|---|---|
| 1 month | 1 | 500 | 100% | free |
| 3 months | 3 | 1500 | 0% | 1500 |
| 6 months | 6 | 3000 | 0% | 3000 |
| 12 months | 12 | 6000 | 8.33% | 5500 (the price of 11 months) |

For "12 months costs 11 months", use a discount of 100/12 = 8.33%; the price rounds to the whole rupee. Admins can add, edit, hide (`is_active`) and delete plans; a plan with subscriptions can only be hidden.

## Payee UPI ID

Admin panel -> Settings -> Subscription payments, or:

```sql
insert into setting (key, text_value) values ('subscription_upi_id', 'name@bank')
on conflict (key) do update set text_value = excluded.text_value, updated_at = now();
```

Until it is set, paid plans return "Subscription payments are not set up yet" at the payment step.

## Checking and troubleshooting

```sql
select status, count(*) from vehicle_subscriptions group by 1;
select * from vehicle_subscriptions where status = 'payment_submitted';  -- waiting for an admin
select public.expire_vehicle_subscriptions();                              -- run the expiry once by hand
select jobname, schedule, active from cron.job;
```

## Deploy

```sh
npx supabase db push
npx supabase functions deploy operator-vehicle-subscriptions admin-subscription-plans admin-vehicle-subscriptions admin-settings booking-payment --use-api
```

`admin-settings` (text values) and `booking-payment` (its UPI helper moved to `_shared/upi.ts`) changed, so redeploy them too. Apply the migration before the functions. Schema source: `supabase/schemas/tables/13b_vehicle_subscriptions.sql`, `supabase/schemas/vehicle_subscriptions.sql`.

## Customer accounts

A guest booking finds the `auth.users` account for the email (or creates one, with an unconfirmed email and no password), which gets the `Customer` role in `public.customers`. `bookings.customer_id` points to it; bookings hold no contact details of their own, so read them with the `booking_contacts` function. The booking form never changes an existing account's name or email, and adds a phone number (`customer_phone` metadata) only when the account has none. Customer accounts do not become operators.

`book_seats` (staff, agent and signed-in bookings) takes no passenger name or phone: a signed-in customer's booking uses their own account, and staff and agent bookings have no `customer_id`.

Migration `20270102100000` copies the dropped columns into `public.booking_contact_archive`; drop that table once it is no longer wanted.

Before adding customer login, turn on email confirmations: with them off, anyone can sign up with an unconfirmed customer's email and take over the account.


# Email notifications

A trigger on `bookings` queues one row in `email_notifications` per recipient when a status or payment status really changes. Every minute `pg_cron` calls the `send-notifications` Edge Function, which sends what is due.

| Event | When | Customer | Operator | Admin |
|---|---|---|---|---|
| `booking_confirmed` | status becomes `confirmed` (UPI reference submitted, or staff booking) | yes | yes | yes |
| `payment_verified` | operator confirms the payment | yes | yes | yes |
| `payment_rejected` | operator rejects it | yes | yes | yes |
| `payment_cancelled` | unpaid booking cancelled (hold expired) | yes | | |
| `booking_cancelled` | any other booking cancelled | yes | yes | yes |

Operators are the owner and active members with `bookings.view`; admins are active Super Admins. An email that no longer matches the booking when it is due is marked `skipped`.

`PATCH operator-vehicle-bookings` accepts an optional `rejection_reason` (up to 500 characters) with `"payment_decision": "reject"`. The customer sees it.

## Setup (each environment)

1. Apply migrations: `supabase migration up` (local) or `supabase db push` (linked).
2. Set the variables from `supabase/functions/.env.example`:
   - Local: copy it to `supabase/functions/.env` (git-ignored) and fill in the values.
   - Hosted: `supabase secrets set --project-ref <ref> RESEND_API_KEY=... EMAIL_FROM_NAME=... EMAIL_FROM_ADDRESS=... APP_ENV=production`. Use a separate project and key for each environment.
   - Where the values live: `RESEND_API_KEY` belongs only in the Supabase secrets or the local `.env`. Never put them in `bookride-web` (browser code), the admin app, a migration, or a committed file.
   - Admin emails are not configured here. Each active Super Admin's login email receives admin notifications from the `platform_members` table. The sender only needs the sender address verified in Resend.
3. Deploy: `supabase functions deploy send-notifications` and `supabase functions deploy operator-vehicle-bookings`. Locally, restart with `supabase stop && supabase start`.
4. In the SQL editor, tell the database where the function is:

```sql
select vault.create_secret('https://<project-ref>.supabase.co/functions/v1/send-notifications', 'notifications_function_url');
-- local: 'http://kong:8000/functions/v1/send-notifications'
```

The function accepts requests without a shared secret, so it is not authenticated. It only sends emails that are already queued in `email_notifications`, and each one is claimed once, so a stray call can only send a queued email earlier than the minute job would.

## Monitoring

```sql
select created_at, event_type, audience, recipient, status, attempts, last_error
  from email_notifications
 where status = 'failed' or (status <> 'sent' and last_error is not null)
 order by created_at desc;

-- send failed emails again
update email_notifications set status = 'pending', attempts = 0, next_attempt_at = now()
 where status = 'failed';
```

A failed send is retried after 1, 5, 15 and 60 minutes, then marked `failed`. Each failure is also in the function logs. `sent` means Resend accepted the email, not that it reached the inbox. Delivery is at least once: if the function stops between sending and recording, Resend drops the repeat using the idempotency key.
