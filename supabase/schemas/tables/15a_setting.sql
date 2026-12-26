-- Operational settings read by database functions. Change a value with a plain
-- UPDATE (no migration needed). Only security definer functions read this table.
create table if not exists public.setting (
  key       text primary key,
  int_value integer check (int_value between 1 and 120),
  text_value text,
  updated_at timestamptz not null default now(),
  constraint setting_has_value check (int_value is not null or text_value is not null)
);

alter table public.setting enable row level security;
revoke all on public.setting from public, anon, authenticated;
