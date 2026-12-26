-- Subscription activation and expiry. See Developer_Readme.md (Vehicle subscriptions).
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
