-- Operational settings read by database functions. Change a value with a plain
-- UPDATE (no migration needed). Only security definer functions read this table.
create table if not exists public.setting (
  key       text primary key,
  int_value integer not null check (int_value between 1 and 120),
  updated_at timestamptz not null default now()
);

alter table public.setting enable row level security;
revoke all on public.setting from public, anon, authenticated;
