-- Route search is implemented as a Supabase Edge Function instead of a Postgres RPC.
drop function if exists public.search_available_routes(text, text, date, integer, text);
