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

  curl -i --location --request POST 'http://127.0.0.1:54321/functions/v1/get-products' \
    --header 'apiKey: sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH' \
    --data '{"name":"Functions"}'

*/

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
