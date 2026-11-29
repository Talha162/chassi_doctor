-- Setup Log: shared car, driver and event (Alan's brief, 26 Nov 2026).
--
-- A member types their car, driver and event once, in the website or the app,
-- and every tool starts filled in from their account.
--
-- 1. Driver name and car number on the car configuration.
-- 2. One current event per member (event, track, date, session). Clients offer
--    it while its date is today or yesterday; nothing expires here.
-- 3. Centre of Gravity setups can be saved.
-- 4. get_my_latest_setups(): the newest saved setup per calculator, so
--    "Fill in from" works across devices.
--
-- Everything runs as the signed-in member (security invoker + RLS).

-- ------------------------------------------------------ 1. driver --------

alter table public.track_configurations
  add column if not exists driver_name text,
  add column if not exists car_number text;

alter table public.track_configurations
  drop constraint if exists track_configurations_driver_name_len,
  add constraint track_configurations_driver_name_len
    check (driver_name is null or char_length(driver_name) <= 80),
  drop constraint if exists track_configurations_car_number_len,
  add constraint track_configurations_car_number_len
    check (car_number is null or char_length(car_number) <= 10);

create or replace function public.get_my_car_configuration()
returns jsonb
language sql stable security invoker
set search_path = public
as $$
  select jsonb_build_object(
    'id', c.id,
    'nickname', coalesce(c.circuit_name, c.track_circuit_name),
    'track_type', c.track_type,
    'surface', c.surface_type,
    'weather', c.weather_condition,
    'engine_position', c.engine_position,
    'aerofoils', case c.aerofoils when true then 'Yes' when false then 'No' end,
    'drive_type', c.extra_setup ->> 'drive_type',
    'driver_name', c.driver_name,
    'car_number', c.car_number,
    'notes', nullif(n.note, ''),
    'created_at', c.created_at
  )
  from public.track_configurations c
  left join public.history_notes n
    on n.user_id = c.user_id
   and n.source_type = 'track'
   and n.source_id = 'track-' || c.id
  where c.user_id = auth.uid()
  order by c.created_at desc
  limit 1
$$;

-- Same as before, plus driver_name and car_number. For notes, driver_name and
-- car_number: leave out (null) to keep what is saved, '' to clear.
drop function if exists public.save_my_car_configuration(text, text, text, text, text, text, text, text);

create or replace function public.save_my_car_configuration(
  track_type text,
  surface text,
  weather text,
  engine_position text,
  aerofoils text,
  drive_type text,
  nickname text default null,
  notes text default null,
  driver_name text default null,
  car_number text default null
)
returns jsonb
language plpgsql security invoker
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  latest uuid;
  v_name text := nullif(trim(coalesce(save_my_car_configuration.nickname, '')), '');
  v_driver text := trim(save_my_car_configuration.driver_name);
  v_number text := trim(save_my_car_configuration.car_number);
begin
  if uid is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  if save_my_car_configuration.track_type not in ('Oval', 'Circuit/Road Course') then
    raise exception 'track_type must be Oval or Circuit/Road Course' using errcode = '22023';
  end if;
  if save_my_car_configuration.surface not in ('Tarmac/Paved', 'Shale/Dirt/Grass') then
    raise exception 'surface must be Tarmac/Paved or Shale/Dirt/Grass' using errcode = '22023';
  end if;
  if save_my_car_configuration.weather not in ('Dry', 'Wet') then
    raise exception 'weather must be Dry or Wet' using errcode = '22023';
  end if;
  if save_my_car_configuration.engine_position not in ('Front', 'Mid', 'Rear') then
    raise exception 'engine_position must be Front, Mid or Rear' using errcode = '22023';
  end if;
  if save_my_car_configuration.aerofoils not in ('Yes', 'No') then
    raise exception 'aerofoils must be Yes or No' using errcode = '22023';
  end if;
  if save_my_car_configuration.drive_type not in ('RWD', 'FWD') then
    raise exception 'drive_type must be RWD or FWD' using errcode = '22023';
  end if;
  if char_length(coalesce(v_driver, '')) > 80 then
    raise exception 'driver_name is limited to 80 characters' using errcode = '22023';
  end if;
  if char_length(coalesce(v_number, '')) > 10 then
    raise exception 'car_number is limited to 10 characters' using errcode = '22023';
  end if;

  update public.track_configurations c set
    track_type = save_my_car_configuration.track_type,
    surface_type = save_my_car_configuration.surface,
    weather_condition = save_my_car_configuration.weather,
    engine_position = save_my_car_configuration.engine_position,
    aerofoils = (save_my_car_configuration.aerofoils = 'Yes'),
    circuit_name = coalesce(v_name, save_my_car_configuration.track_type),
    extra_setup = coalesce(c.extra_setup, '{}'::jsonb)
      || jsonb_build_object('drive_type', save_my_car_configuration.drive_type),
    driver_name = case when v_driver is null then c.driver_name else nullif(v_driver, '') end,
    car_number = case when v_number is null then c.car_number else nullif(v_number, '') end
  where c.user_id = uid;

  if not found then
    insert into public.track_configurations
      (user_id, track_type, surface_type, weather_condition, engine_position,
       aerofoils, circuit_name, extra_setup, driver_name, car_number)
    values
      (uid, save_my_car_configuration.track_type, save_my_car_configuration.surface,
       save_my_car_configuration.weather, save_my_car_configuration.engine_position,
       save_my_car_configuration.aerofoils = 'Yes',
       coalesce(v_name, save_my_car_configuration.track_type),
       jsonb_build_object('drive_type', save_my_car_configuration.drive_type),
       nullif(v_driver, ''), nullif(v_number, ''));
  end if;

  select c.id into latest from public.track_configurations c
  where c.user_id = uid order by c.created_at desc limit 1;

  if save_my_car_configuration.notes is not null then
    insert into public.history_notes (user_id, source_type, source_id, note, updated_at)
    values (uid, 'track', 'track-' || latest, trim(save_my_car_configuration.notes), now())
    on conflict (user_id, source_type, source_id)
    do update set note = excluded.note, updated_at = excluded.updated_at;
  end if;

  return public.get_my_car_configuration();
end
$$;

revoke all on function public.save_my_car_configuration(text, text, text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.save_my_car_configuration(text, text, text, text, text, text, text, text, text, text) to authenticated;

-- ------------------------------------------------- 2. current event ------

create table if not exists public.current_events (
  user_id uuid primary key references auth.users (id) on delete cascade,
  event_name text check (event_name is null or char_length(event_name) <= 80),
  track_name text check (track_name is null or char_length(track_name) <= 80),
  event_date date not null,
  -- Practice, Qualifying, Race 1, Race 2, Heat 1, Heat 2, Final, Test day,
  -- or anything the driver types (Other).
  session text check (session is null or char_length(session) <= 40),
  updated_at timestamptz not null default now()
);

alter table public.current_events enable row level security;

drop policy if exists current_events_own on public.current_events;
create policy current_events_own on public.current_events
  for all to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- The member's current event, or null. Clients decide if it is still current
-- (event_date today or yesterday).
create or replace function public.get_my_current_event()
returns jsonb
language sql stable security invoker
set search_path = public
as $$
  select jsonb_build_object(
    'event_name', e.event_name,
    'track_name', e.track_name,
    'event_date', e.event_date,
    'session', e.session,
    'updated_at', e.updated_at
  )
  from public.current_events e
  where e.user_id = auth.uid()
$$;

-- Replaces the member's current event (latest save wins). event_date
-- defaults to today; blank text is stored as null.
create or replace function public.save_my_current_event(
  event_name text default null,
  track_name text default null,
  event_date date default null,
  session text default null
)
returns jsonb
language plpgsql security invoker
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  insert into public.current_events as e (user_id, event_name, track_name, event_date, session, updated_at)
  values (
    uid,
    nullif(trim(save_my_current_event.event_name), ''),
    nullif(trim(save_my_current_event.track_name), ''),
    coalesce(save_my_current_event.event_date, current_date),
    nullif(trim(save_my_current_event.session), ''),
    now()
  )
  on conflict (user_id) do update set
    event_name = excluded.event_name,
    track_name = excluded.track_name,
    event_date = excluded.event_date,
    session = excluded.session,
    updated_at = excluded.updated_at;
  return public.get_my_current_event();
end
$$;

revoke all on function public.get_my_current_event() from public, anon;
grant execute on function public.get_my_current_event() to authenticated;
revoke all on function public.save_my_current_event(text, text, date, text) from public, anon;
grant execute on function public.save_my_current_event(text, text, date, text) to authenticated;

-- ---------------------------------------------- 3. Centre of Gravity -----

alter table public.saved_setups drop constraint saved_setups_tool_check;
alter table public.saved_setups add constraint saved_setups_tool_check
  check (tool in ('corner-weight', 'motion-ratio', 'ifs-roll-centre', 'beam-axle',
                  'beam-axle-roll-centre', 'setup-record', 'centre-of-gravity'));

-- --------------------------------------------- 4. latest per tool --------

create or replace function public.get_my_latest_setups()
returns table (
  id uuid,
  tool text,
  state_key text,
  name text,
  track_name text,
  event_date date,
  notes text,
  data jsonb,
  source text,
  created_at timestamptz,
  updated_at timestamptz
)
language sql stable security invoker
set search_path = public
as $$
  select distinct on (s.tool)
    s.id, s.tool, s.state_key, s.name, s.track_name, s.event_date, s.notes,
    s.data, s.source, s.created_at, s.updated_at
  from public.saved_setups s
  where s.user_id = auth.uid()
  order by s.tool, s.updated_at desc
$$;

revoke all on function public.get_my_latest_setups() from public, anon;
grant execute on function public.get_my_latest_setups() to authenticated;
