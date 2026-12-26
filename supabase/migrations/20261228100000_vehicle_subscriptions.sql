-- Vehicle subscriptions: an operator pays a plan (1/3/6/12 months) for each vehicle.
-- Plans are admin-managed. Price = base_price reduced by discount_percent.
-- Payment mirrors seat booking: UPI QR, then the operator submits the UTR, then
-- a platform admin confirms it. A free plan (price 0) activates immediately.

create type subscription_status as enum
  ('pending_payment','payment_submitted','active','rejected','expired','cancelled');

create table public.subscription_plans (
  id               uuid primary key default gen_random_uuid(),
  name             text not null check (length(trim(name)) between 1 and 60),
  months           smallint not null unique check (months between 1 and 60),
  base_price       numeric(10,2) not null check (base_price >= 0),
  discount_percent numeric(5,2) not null default 0 check (discount_percent between 0 and 100),
  -- Payable amount in whole rupees, derived so it can never drift from the inputs.
  price            numeric(10,2) generated always as (round(base_price * (100 - discount_percent) / 100)) stored,
  is_active        boolean not null default true,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create table public.vehicle_subscriptions (
  id                   uuid primary key default gen_random_uuid(),
  vehicle_id           uuid not null references public.vehicles(id) on delete cascade,
  operator_id          uuid not null references public.operators(id) on delete cascade,
  plan_id              uuid not null references public.subscription_plans(id) on delete restrict,
  -- Copied from the plan when chosen, so later plan edits never change what was bought.
  plan_name            text not null,
  months               smallint not null,
  discount_percent     numeric(5,2) not null,
  amount               numeric(10,2) not null check (amount >= 0),
  status               subscription_status not null default 'pending_payment',
  upi_transaction_id   text unique,
  payment_submitted_at timestamptz,
  reviewed_by          uuid references auth.users(id),
  reviewed_at          timestamptz,
  starts_at            timestamptz,
  ends_at              timestamptz,
  created_at           timestamptz not null default now(),
  check ((upi_transaction_id is null) = (payment_submitted_at is null))
);

create index vehicle_subscriptions_vehicle on public.vehicle_subscriptions (vehicle_id, created_at desc);
create index vehicle_subscriptions_operator on public.vehicle_subscriptions (operator_id, created_at desc);
create index vehicle_subscriptions_status on public.vehicle_subscriptions (status) where status in ('payment_submitted','active');

-- Same access model as setting: only service-role Edge Functions read or write these.
alter table public.subscription_plans enable row level security;
alter table public.vehicle_subscriptions enable row level security;
revoke all on public.subscription_plans, public.vehicle_subscriptions from public, anon, authenticated;

-- Settings can now hold text (the subscription UPI ID) as well as numbers.
alter table public.setting add column text_value text;
alter table public.setting alter column int_value drop not null;
alter table public.setting add constraint setting_has_value
  check (int_value is not null or text_value is not null);

-- Makes a paid (or free) subscription active. A renewal starts when the vehicle's
-- current paid period ends, so time already paid for is never lost.
create or replace function public.activate_vehicle_subscription(p_id uuid, p_reviewer uuid)
returns public.vehicle_subscriptions
language plpgsql security definer set search_path = public as $$
declare
  v_sub vehicle_subscriptions%rowtype;
  v_start timestamptz;
begin
  select * into v_sub from vehicle_subscriptions where id = p_id for update;
  if not found then raise exception 'subscription not found'; end if;
  if not (v_sub.status = 'payment_submitted' or (v_sub.status = 'pending_payment' and v_sub.amount = 0)) then
    raise exception 'subscription is not awaiting confirmation';
  end if;

  select greatest(now(), coalesce(max(ends_at), now())) into v_start
    from vehicle_subscriptions
   where vehicle_id = v_sub.vehicle_id and status = 'active' and id <> p_id;

  update vehicle_subscriptions
     set status = 'active', starts_at = v_start,
         ends_at = v_start + make_interval(months => v_sub.months),
         reviewed_by = p_reviewer, reviewed_at = now()
   where id = p_id
   returning * into v_sub;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (p_reviewer, 'subscription.activated', 'vehicle_subscription', p_id,
          jsonb_build_object('vehicle_id', v_sub.vehicle_id, 'months', v_sub.months,
                             'amount', v_sub.amount, 'ends_at', v_sub.ends_at));
  return v_sub;
end $$;

revoke all on function public.activate_vehicle_subscription(uuid, uuid) from public, anon, authenticated;
grant execute on function public.activate_vehicle_subscription(uuid, uuid) to service_role;

create or replace function public.expire_vehicle_subscriptions() returns void
language sql security definer set search_path = public as $$
  update vehicle_subscriptions set status = 'expired'
   where status = 'active' and ends_at <= now();
$$;

revoke all on function public.expire_vehicle_subscriptions() from public, anon, authenticated;

select cron.schedule('expire-vehicle-subscriptions', '5 * * * *',
                     $$select public.expire_vehicle_subscriptions()$$);

-- Starting plans. base_price is a placeholder of 500 per month: edit the real
-- prices in the admin panel. 1 month is free (100% off); 12 months costs 11 months.
insert into public.subscription_plans (name, months, base_price, discount_percent) values
  ('1 month',   1,  500, 100),
  ('3 months',  3, 1500, 0),
  ('6 months',  6, 3000, 0),
  ('12 months', 12, 6000, 8.33)
on conflict (months) do nothing;

notify pgrst, 'reload schema';
