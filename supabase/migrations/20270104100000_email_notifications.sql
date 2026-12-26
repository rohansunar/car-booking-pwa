-- Booking and payment emails, and a reason for rejected payments.

alter table public.bookings add column rejection_reason text
  check (length(rejection_reason) <= 500);

drop function public.review_booking_payment(uuid,uuid,uuid,uuid,text);

create function public.review_booking_payment(
  p_vehicle uuid,
  p_booking uuid,
  p_operator uuid,
  p_actor uuid,
  p_decision text,
  p_reason text default null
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
  end,
  rejection_reason = case when p_decision = 'reject'
    then nullif(left(trim(p_reason), 500), '') end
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

revoke all on function public.review_booking_payment(uuid,uuid,uuid,uuid,text,text)
  from public, anon, authenticated;
grant execute on function public.review_booking_payment(uuid,uuid,uuid,uuid,text,text)
  to service_role;

-- Booking and payment emails. A trigger on bookings queues one row per
-- recipient; the send-notifications Edge Function delivers them.
-- See Developer_Readme.md (Email notifications).

create table public.email_notifications (
  id              uuid primary key default gen_random_uuid(),
  booking_id      uuid not null references public.bookings(id) on delete cascade,
  event_type      text not null check (event_type in (
                    'booking_created', 'booking_confirmed', 'payment_verified',
                    'payment_rejected', 'payment_cancelled', 'booking_cancelled')),
  audience        text not null check (audience in ('customer', 'operator', 'admin')),
  recipient       text not null,
  status          text not null default 'pending'
                    check (status in ('pending', 'sending', 'sent', 'failed', 'skipped')),
  attempts        int not null default 0,
  next_attempt_at timestamptz not null default now(),
  locked_at       timestamptz,
  sent_at         timestamptz,
  provider_id     text,
  last_error      text,
  created_at      timestamptz not null default now(),
  -- A booking reaches each event once, so each recipient hears of it once.
  unique (booking_id, event_type, audience, recipient)
);

create index email_notifications_due on public.email_notifications (next_attempt_at)
  where status in ('pending', 'sending');

alter table public.email_notifications enable row level security;
revoke all on public.email_notifications from public, anon, authenticated;
grant select, update on public.email_notifications to service_role;

create function public.enqueue_booking_email(
  p_booking public.bookings, p_event text, p_audiences text[])
returns void
language sql security definer set search_path = public as $$
  insert into email_notifications (booking_id, event_type, audience, recipient)
  select p_booking.id, p_event, r.audience, lower(trim(u.email))
  from (
    select 'customer' as audience, p_booking.customer_id as user_id
    union
    select 'operator', o.owner_id from operators o where o.id = p_booking.operator_id
    union
    select 'operator', m.user_id
      from operator_members m
      join role_permissions rp
        on rp.role_id = m.role_id and rp.permission_key = 'bookings.view'
     where m.operator_id = p_booking.operator_id and m.status = 'active'
    union
    select 'admin', pm.user_id
      from platform_members pm
      join roles ro
        on ro.id = pm.role_id and ro.scope = 'platform' and ro.name = 'Super Admin'
     where pm.status = 'active'
  ) r
  join auth.users u on u.id = r.user_id
  where r.audience = any(p_audiences) and nullif(trim(u.email), '') is not null
  on conflict do nothing;
$$;

create function public.queue_booking_emails()
returns trigger
language plpgsql security definer set search_path = public as $$
declare
  everyone constant text[] := array['customer', 'operator', 'admin'];
  status_changed boolean := tg_op = 'INSERT';
  payment_changed boolean := false;
begin
  if tg_op = 'UPDATE' then
    status_changed := old.status is distinct from new.status;
    payment_changed := old.payment_status is distinct from new.payment_status;
  end if;

  if status_changed then
    if new.status = 'pending' and tg_op = 'INSERT' then
      -- Unpaid holds are hidden from operators, so only the customer is told.
      perform enqueue_booking_email(new, 'booking_created', array['customer']);
    elsif new.status = 'confirmed' then
      perform enqueue_booking_email(new, 'booking_confirmed', everyone);
    elsif new.status = 'cancelled' and tg_op = 'UPDATE' then
      if old.status = 'pending' and new.payment_status = 'not_submitted' then
        perform enqueue_booking_email(new, 'payment_cancelled', array['customer']);
      else
        perform enqueue_booking_email(new, 'booking_cancelled', everyone);
      end if;
    end if;
  end if;

  if payment_changed and new.payment_status = 'verified' then
    perform enqueue_booking_email(new, 'payment_verified', everyone);
  elsif payment_changed and new.payment_status = 'rejected' then
    perform enqueue_booking_email(new, 'payment_rejected', everyone);
  end if;
  return null;
exception when others then
  -- An email problem must never undo a booking or a payment.
  raise warning 'queue_booking_emails failed for booking %: %', new.id, sqlerrm;
  return null;
end $$;

create trigger bookings_queue_emails
  after insert or update of status, payment_status on public.bookings
  for each row execute function public.queue_booking_emails();

-- Hands due emails to one sender at a time. A row left in 'sending' by a sender
-- that died is picked up again after ten minutes.
create function public.claim_email_notifications(p_limit int default 20)
returns setof public.email_notifications
language plpgsql security definer set search_path = public as $$
begin
  update email_notifications
     set status = 'failed', last_error = 'sender stopped before reporting a result'
   where status = 'sending' and attempts >= 5 and locked_at < now() - interval '10 minutes';

  return query
  update email_notifications n
     set status = 'sending', attempts = n.attempts + 1, locked_at = now()
   where n.id in (
     select d.id from email_notifications d
      where (d.status = 'pending' and d.next_attempt_at <= now())
         or (d.status = 'sending' and d.locked_at < now() - interval '10 minutes')
      order by d.created_at
      limit p_limit
      for update skip locked)
  returning n.*;
end $$;

-- Everything a template may show, read when the email is sent.
create function public.booking_email_context(p_booking uuid)
returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'booking_number', b.booking_number,
    'status', b.status,
    'payment_status', b.payment_status,
    'total_amount', b.total_amount,
    'transaction_id', b.upi_transaction_id,
    'rejection_reason', b.rejection_reason,
    'service_date', b.service_date,
    'expires_at', b.expires_at,
    'time_zone', t.time_zone,
    'from_name', fl.name,
    'to_name', tl.name,
    'departs_time', coalesce(fs.departs_time, fs.arrives_time),
    'pickup_point', pp.name,
    'dropoff_point', dp.name,
    'vehicle_plate', v.plate_no,
    'seats', coalesce((select jsonb_agg(distinct s.seat_code)
                         from booking_seats s where s.booking_id = b.id), '[]'::jsonb),
    'customer_name', c.name,
    'customer_phone', c.phone,
    'customer_email', c.email,
    'operator_name', public.user_display_name(o.owner_id),
    'operator_phone', public.user_phone(o.owner_id),
    'operator_email', (select u.email from auth.users u where u.id = o.owner_id))
  from bookings b
  join trips t on t.id = b.trip_id
  join vehicles v on v.id = t.vehicle_id
  join operators o on o.id = b.operator_id
  join trip_stops fs on fs.id = b.start_stop_id
  join locations fl on fl.id = fs.location_id
  join trip_stops ts on ts.id = b.end_stop_id
  join locations tl on tl.id = ts.location_id
  left join location_points pp on pp.id = b.pickup_point_id
  left join location_points dp on dp.id = b.dropoff_point_id
  left join lateral public.booking_contacts(array[b.id]) c on true
  where b.id = p_booking;
$$;

-- Calls the sender when something is due. The URL and shared secret are kept in
-- Vault, separately in each environment; without them nothing is called.
create function public.dispatch_email_notifications()
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_url text;
  v_secret text;
begin
  if not exists (
    select 1 from email_notifications
     where (status = 'pending' and next_attempt_at <= now())
        or (status = 'sending' and locked_at < now() - interval '10 minutes')
  ) then return; end if;

  select decrypted_secret into v_url from vault.decrypted_secrets
   where name = 'notifications_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets
   where name = 'notifications_secret';
  if v_url is null or v_secret is null then
    raise warning 'email notifications are queued but the Vault secrets are not set';
    return;
  end if;

  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json',
                                  'x-notifications-secret', v_secret),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000);
end $$;

revoke all on function public.enqueue_booking_email(public.bookings, text, text[])
  from public, anon, authenticated, service_role;
revoke all on function public.queue_booking_emails()
  from public, anon, authenticated, service_role;
revoke all on function public.claim_email_notifications(int) from public, anon, authenticated;
revoke all on function public.booking_email_context(uuid) from public, anon, authenticated;
revoke all on function public.dispatch_email_notifications()
  from public, anon, authenticated, service_role;
grant execute on function public.claim_email_notifications(int) to service_role;
grant execute on function public.booking_email_context(uuid) to service_role;

create extension if not exists pg_net;
create extension if not exists pg_cron;

select cron.schedule('send-email-notifications', '* * * * *',
                     $$select public.dispatch_email_notifications()$$);
