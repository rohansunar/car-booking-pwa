-- Dispatch no longer sends the notifications secret, which was removed from the
-- codebase. Only the notifications_function_url Vault secret is needed.
-- Replaces the version in 20270104100000, which may already be applied.

create or replace function public.dispatch_email_notifications()
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_url text;
begin
  if not exists (
    select 1 from email_notifications
     where (status = 'pending' and next_attempt_at <= now())
        or (status = 'sending' and locked_at < now() - interval '10 minutes')
  ) then return; end if;

  select decrypted_secret into v_url from vault.decrypted_secrets
   where name = 'notifications_function_url';
  if v_url is null then
    raise warning 'email notifications are queued but the notifications_function_url Vault secret is not set';
    return;
  end if;

  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json'),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000);
end $$;

revoke all on function public.dispatch_email_notifications()
  from public, anon, authenticated, service_role;
