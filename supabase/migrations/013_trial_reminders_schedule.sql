create or replace function public.call_trial_reminders(body jsonb) returns bigint
language sql security definer set search_path = public, extensions as $$
  select net.http_post(
    url := 'https://pmhsmskjxywqtkyhdvgj.supabase.co/functions/v1/trial-reminders',
    headers := jsonb_build_object('content-type', 'application/json',
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'trial_reminders_cron_secret')),
    body := body,
    timeout_milliseconds := 60000);
$$;
revoke all on function public.call_trial_reminders(jsonb) from public, anon, authenticated;
select cron.schedule('trial-reminders', '*/10 * * * *', $$select public.call_trial_reminders('{}'::jsonb)$$);
select cron.schedule('trial-reminders-monthly-test', '0 9 1 * *', $$select public.call_trial_reminders('{"mode":"monthly-test"}'::jsonb)$$);
select jobname, schedule from cron.job order by jobid;
