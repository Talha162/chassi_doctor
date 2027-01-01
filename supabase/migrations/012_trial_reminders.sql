-- Trial reminder emails (UK DMCC subscription rules, agreed with Alan 1 Jan 2027).
-- RevenueCat sends subscription events to the revenuecat-webhook Edge Function, which
-- records each free trial here. The trial-reminders function emails the member 24 hours
-- after the trial starts (about 2 days before the first payment) through Brevo.
-- Only the service role reads or writes these tables.

create table if not exists public.subscription_trials (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  original_transaction_id text not null,
  store text,
  product_id text not null,
  environment text not null default 'PRODUCTION',
  country_code text,
  currency text,
  started_at timestamptz not null,
  trial_ends_at timestamptz not null,
  cancelled_at timestamptz,
  ended_at timestamptz,
  reminder_sent_at timestamptz,
  reminder_attempts int not null default 0,
  reminder_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, original_transaction_id)
);
create index if not exists subscription_trials_due
  on public.subscription_trials (started_at) where reminder_sent_at is null;

-- What a member pays after the trial, per store, product and currency. Kept in step with
-- the prices set in Google Play and App Store Connect.
create table if not exists public.subscription_prices (
  store text not null,
  product_id text not null,
  currency text not null,
  amount numeric(10,2) not null,
  period text not null check (period in ('month', 'year')),
  primary key (store, product_id, currency)
);

create table if not exists public.revenuecat_events (
  id text primary key,
  type text,
  app_user_id text,
  received_at timestamptz not null default now(),
  payload jsonb not null
);

create table if not exists public.email_log (
  id bigserial primary key,
  kind text not null,
  to_email text,
  trial_id uuid,
  ok boolean not null,
  detail text,
  created_at timestamptz not null default now()
);

alter table public.subscription_trials enable row level security;
alter table public.subscription_prices enable row level security;
alter table public.revenuecat_events enable row level security;
alter table public.email_log enable row level security;

-- Prices as set in the stores on 1 Jan 2027.
insert into public.subscription_prices (store, product_id, currency, amount, period) values
  ('APP_STORE', 'com.chassisdoctor.app.all_access.monthly', 'GBP', 7.99, 'month'),
  ('APP_STORE', 'com.chassisdoctor.app.all_access.yearly', 'GBP', 69.99, 'year'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.monthly', 'GBP', 7.99, 'month'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.yearly', 'GBP', 69.99, 'year'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.monthly', 'USD', 8.49, 'month'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.yearly', 'USD', 74.99, 'year'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.monthly', 'EUR', 9.99, 'month'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.yearly', 'EUR', 84.99, 'year'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.monthly', 'AUD', 13.99, 'month'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.yearly', 'AUD', 124.99, 'year'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.monthly', 'NZD', 17.99, 'month'),
  ('PLAY_STORE', 'com.chassisdoctor.app.all_access.yearly', 'NZD', 159.99, 'year')
on conflict (store, product_id, currency) do update set amount = excluded.amount, period = excluded.period;
