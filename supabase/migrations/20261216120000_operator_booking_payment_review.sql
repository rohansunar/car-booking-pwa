do $$
begin
  if not exists (
    select 1 from pg_type t join pg_namespace n on n.oid = t.typnamespace
    where t.typname = 'payment_status' and n.nspname = 'public'
  ) then
    create type public.payment_status as enum ('not_submitted','submitted','verified','rejected');
  end if;
end $$;

alter table public.bookings
  drop constraint if exists bookings_payment_status_check,
  drop constraint if exists bookings_check1;

alter table public.bookings
  alter column payment_status drop default,
  alter column payment_status type public.payment_status
    using payment_status::text::public.payment_status,
  alter column payment_status set default 'not_submitted'::public.payment_status;

alter table public.bookings
  add constraint bookings_payment_utr_check
  check ((payment_status = 'not_submitted' and upi_transaction_id is null)
      or (payment_status <> 'not_submitted' and upi_transaction_id is not null));

insert into public.permissions (key, scope, description)
values ('bookings.payment_review', 'operator', 'Confirm or reject submitted booking payments')
on conflict (key) do nothing;

insert into public.role_permissions (role_id, permission_key)
select r.id, 'bookings.payment_review'
from public.roles r
where r.scope = 'operator'
  and r.operator_id is null
  and r.name in ('Owner', 'Manager', 'Booking Clerk')
on conflict do nothing;

create function public.review_booking_payment(
  p_vehicle uuid,
  p_booking uuid,
  p_operator uuid,
  p_actor uuid,
  p_decision text
)
returns payment_status
language plpgsql security definer set search_path = public as $$
declare
  v_status payment_status;
begin
  if p_decision is null or p_decision not in ('confirm', 'reject') then
    raise exception 'invalid payment review decision';
  end if;

  update bookings b
  set payment_status = case p_decision
    when 'confirm' then 'verified'::payment_status
    else 'rejected'::payment_status
  end
  where b.id = p_booking
    and b.operator_id = p_operator
    and b.payment_status = 'submitted'
    and exists (
      select 1 from trips t
      where t.id = b.trip_id and t.vehicle_id = p_vehicle
    )
  returning b.payment_status into v_status;

  if v_status is null then
    raise exception 'booking payment is not awaiting review' using errcode = 'P0001';
  end if;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (
    p_actor,
    case p_decision when 'confirm' then 'booking.payment_verified' else 'booking.payment_rejected' end,
    'booking',
    p_booking,
    jsonb_build_object('payment_status', v_status)
  );
  return v_status;
end $$;

revoke all on function public.review_booking_payment(uuid,uuid,uuid,uuid,text)
  from public, anon, authenticated;
grant execute on function public.review_booking_payment(uuid,uuid,uuid,uuid,text)
  to service_role;
