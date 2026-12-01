# Deploy your POST function:
```
    npx supabase functions deploy search-available-routes --use-api
```

# Push seed data to Supabase Cloud
```
npx supabase db push --dry-run --remote
npx supabase db push --include-seed --remote
```
