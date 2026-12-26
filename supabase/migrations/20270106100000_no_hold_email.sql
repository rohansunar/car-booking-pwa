-- Seat holds no longer send the "Your seats are on hold" email. Replaces the
-- trigger function from 20270104100000, and skips any hold emails already queued.

create or replace function public.queue_booking_emails()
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
    -- Seat holds (status pending) are not emailed.
    if new.status = 'confirmed' then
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

update public.email_notifications
   set status = 'skipped', last_error = 'seat hold emails are no longer sent'
 where event_type = 'booking_created' and status in ('pending', 'sending');
