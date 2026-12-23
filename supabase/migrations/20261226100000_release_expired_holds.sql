-- Releases seats of bookings whose payment was not submitted before the hold ended.
-- release_expired_bookings() existed but nothing called it.

create or replace function public.release_expired_bookings() returns void
language sql security definer set search_path = public as $$
  -- expires_at is timestamptz and now() is an absolute instant, so the check
  -- is the same in every time zone. A booking whose payment was submitted is
  -- never touched. Data-modifying CTEs run even when not referenced.
  with released as (
    update bookings set status = 'cancelled'
     where status = 'pending' and payment_status = 'not_submitted' and expires_at <= now()
    returning id, expires_at
  ), freed as (
    update booking_seats set active = false
     where booking_id in (select id from released)
  )
  insert into audit_log (actor_id, action, entity, entity_id, detail)
  select null, 'booking.hold_expired', 'booking', id,
         jsonb_build_object('expires_at', expires_at)
    from released;
$$;

revoke all on function public.release_expired_bookings() from public, anon, authenticated;

-- Unpaid holds are released within a minute of expiring.
create extension if not exists pg_cron;

create index if not exists bookings_pending_expiry
  on public.bookings (expires_at) where status = 'pending';

select cron.schedule('release-expired-bookings', '* * * * *',
                     $$select public.release_expired_bookings()$$);
