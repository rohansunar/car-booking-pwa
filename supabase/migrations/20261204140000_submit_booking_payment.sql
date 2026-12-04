alter table public.bookings
  add column upi_transaction_id text unique,
  add column payment_status text not null default 'not_submitted'
    check (payment_status in ('not_submitted','submitted','verified','rejected')),
  add constraint bookings_payment_reference_check check (
    (payment_status = 'not_submitted' and upi_transaction_id is null)
    or (payment_status <> 'not_submitted' and upi_transaction_id is not null)
  );

-- Accept a guest's UPI reference and confirm the booking in one transaction.
create function public.submit_guest_booking_payment(p_booking uuid, p_utr text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_booking bookings%rowtype;
begin
  if p_utr is null or p_utr !~ '^[A-Za-z0-9/-]{6,64}$' then
    raise exception 'invalid UPI transaction ID';
  end if;

  select * into v_booking from bookings where id = p_booking for update;
  if not found or v_booking.booked_by is not null then raise exception 'guest booking not found'; end if;
  if v_booking.status <> 'pending' or v_booking.payment_status <> 'not_submitted' then
    raise exception 'booking is not awaiting payment submission';
  end if;
  if v_booking.expires_at is null or v_booking.expires_at <= now() then
    raise exception 'booking payment hold expired';
  end if;
  if not exists (select 1 from booking_seats where booking_id = p_booking and active) then
    raise exception 'booking has no active seats';
  end if;

  update bookings
  set upi_transaction_id = p_utr,
      payment_status = 'submitted',
      status = 'confirmed',
      expires_at = null
  where id = p_booking;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (null, 'booking.payment_submitted', 'booking', p_booking,
          jsonb_build_object('payment_status', 'submitted'));
  return p_booking;
end $$;

revoke all on function public.submit_guest_booking_payment(uuid,text) from public, anon, authenticated;
grant execute on function public.submit_guest_booking_payment(uuid,text) to service_role;
