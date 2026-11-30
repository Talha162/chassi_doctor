-- Setup Support API (for Alan's Setup Record on chassis-doctor.com).
--
-- 1. chassis_advice_areas: tags every Setup Support recommendation with the
--    part of the car it is about. Kept apart from chassis_combination_advice,
--    keyed on the adjustment text, so re-importing the advice spreadsheet
--    keeps the tags. Admins can edit it.
-- 2. get_setup_advice(...): car/track details + the problem in, the same
--    recommendations the app shows out, each with its area tag.
-- 3. get_my_car_configuration() / save_my_car_configuration(...): the app's
--    Track / Car Configuration, readable and writable by the website, so
--    nobody types it twice.
--
-- All functions run as the signed-in user (security invoker), so RLS applies:
-- a user only ever sees and changes their own configuration.

-- ---------------------------------------------------------------- areas ----

create table if not exists public.chassis_advice_areas (
  adjustment text primary key,
  area text not null check (area in (
    'weights', 'springs', 'rc', 'arb', 'cog', 'circ', 'tyres', 'align',
    'dampers', 'ride', 'bias', 'diff', 'aero', 'geometry', 'driving'
  )),
  updated_at timestamptz not null default now()
);

alter table public.chassis_advice_areas enable row level security;

drop policy if exists chassis_advice_areas_select on public.chassis_advice_areas;
create policy chassis_advice_areas_select on public.chassis_advice_areas
  for select to authenticated using (true);

drop policy if exists chassis_advice_areas_admin_write on public.chassis_advice_areas;
create policy chassis_advice_areas_admin_write on public.chassis_advice_areas
  for all to authenticated
  using (public.is_admin(auth.uid())) with check (public.is_admin(auth.uid()));

-- Human-readable names for the area keys. The first eleven keys match the
-- sections of the Setup Record mock-up.
create or replace function public.advice_area_label(area text)
returns text language sql immutable as $$
  select case area
    when 'weights'  then 'Corner weights'
    when 'springs'  then 'Springs'
    when 'rc'       then 'Roll centres'
    when 'arb'      then 'Anti-roll bars'
    when 'cog'      then 'CoG height'
    when 'circ'     then 'Tyre sizes / stagger'
    when 'tyres'    then 'Tyre pressures'
    when 'align'    then 'Alignment'
    when 'dampers'  then 'Dampers'
    when 'ride'     then 'Ride heights'
    when 'bias'     then 'Brake bias'
    when 'diff'     then 'Diff'
    when 'aero'     then 'Aerofoils / wings'
    when 'geometry' then 'Suspension geometry'
    when 'driving'  then 'Driving / note'
  end
$$;

-- Tag the current advice. Order matters: the first matching rule wins.
insert into public.chassis_advice_areas (adjustment, area)
select adjustment,
  case
    when adjustment ~* '^note:'                                   then 'driving'
    when adjustment ~* 'damper'                                   then 'dampers'
    when adjustment ~* 'brake bias'                               then 'bias'
    when adjustment ~* 'differential|\mdiff\M'                    then 'diff'
    when adjustment ~* '\mwing\M'                                   then 'aero'
    when adjustment ~* 'tyre pressure'                            then 'tyres'
    when adjustment ~* 'stagger'                                  then 'circ'
    when adjustment ~* 'cross weight|weight percentage'          then 'weights'
    when adjustment ~* 'anti-roll geometry|anti-dive|anti-squat|IRC length|wheelbase|driveshaft'
                                                                  then 'geometry'
    when adjustment ~* '\mARBs?\M|anti-roll bar'                  then 'arb'
    when adjustment ~* 'roll centre|panhard|watts'                then 'rc'
    when adjustment ~* 'spring|wheel rate|motion ratio'           then 'springs'
    when adjustment ~* 'centre of gravity|CofG|\mCoG\M'           then 'cog'
    when adjustment ~* 'camber|castor|caster|toe|ackermann|bump steer'
                                                                  then 'align'
    when adjustment ~* 'ride height'                              then 'ride'
  end
from (select distinct adjustment from public.chassis_combination_advice) a
where adjustment is not null
on conflict (adjustment) do nothing;

-- ---------------------------------------------------------------- advice ---

-- Accepts the labels used on the app's Track / Car Configuration screen
-- ("Circuit/Road Course", "Tarmac/Paved", "Yes"...) and short forms.
-- stage: entry | mid | exit   symptom: understeer | oversteer
create or replace function public.get_setup_advice(
  track_type text,
  surface text,
  engine_position text,
  aerofoils text,
  weather text,
  drive_type text,
  stage text,
  symptom text
)
returns table (
  rank int,
  adjustment text,
  reason text,
  setup_level text,
  priority text,
  area text,
  area_label text
)
language sql stable security invoker
set search_path = public
as $$
  with p as (
    select
      case
        when lower(trim(get_setup_advice.track_type)) = 'oval' then 'Oval'
        when lower(trim(get_setup_advice.track_type)) in ('circuit', 'circuit/road course', 'road course') then 'Circuit'
      end as track,
      case
        when lower(trim(get_setup_advice.surface)) in ('tarmac', 'tarmac/paved', 'paved') then 'Tarmac'
        when lower(trim(get_setup_advice.surface)) in ('dirt', 'shale', 'grass', 'shale/dirt/grass') then 'Dirt'
      end as surf,
      case
        when lower(trim(get_setup_advice.engine_position)) = 'front' then 'Front'
        when lower(trim(get_setup_advice.engine_position)) = 'mid' then 'Mid'
      end as engine,
      case
        when lower(trim(get_setup_advice.aerofoils)) in ('yes', 'true') then true
        when lower(trim(get_setup_advice.aerofoils)) in ('no', 'false') then false
      end as aero,
      case
        when lower(trim(get_setup_advice.weather)) = 'dry' then 'Dry'
        when lower(trim(get_setup_advice.weather)) = 'wet' then 'Wet'
      end as wx,
      case
        when lower(trim(get_setup_advice.drive_type)) in ('rwd', 'rear-wheel drive', 'rear wheel drive') then 'RWD'
        when lower(trim(get_setup_advice.drive_type)) in ('fwd', 'front-wheel drive', 'front wheel drive') then 'FWD'
      end as drive,
      case
        when lower(trim(get_setup_advice.stage)) in ('entry', 'corner entry') then 'Entry'
        when lower(trim(get_setup_advice.stage)) in ('mid', 'mid-corner', 'mid corner') then 'Mid'
        when lower(trim(get_setup_advice.stage)) in ('exit', 'corner exit') then 'Exit'
      end || ' ' ||
      case
        when lower(trim(get_setup_advice.symptom)) = 'understeer' then 'Understeer'
        when lower(trim(get_setup_advice.symptom)) = 'oversteer' then 'Oversteer'
      end as sym
  )
  select
    (row_number() over (order by
      case lower(a.setup_level) when 'secondary' then 0 when 'primary' then 1 else 2 end,
      case upper(a.priority) when 'H' then 0 when 'M' then 1 when 'L' then 2 else 1 end,
      a.adjustment))::int,
    a.adjustment,
    a.reason,
    a.setup_level,
    a.priority,
    coalesce(t.area, 'geometry'),
    public.advice_area_label(coalesce(t.area, 'geometry'))
  from p
  join public.chassis_combination_advice a
    on a.track_type = p.track
   and a.surface = p.surf
   and a.engine_position = p.engine
   and a.has_aero = p.aero
   and a.weather = p.wx
   and a.drive_type = p.drive
   and lower(a.symptom) = lower(p.sym)
  left join public.chassis_advice_areas t on t.adjustment = a.adjustment
  order by 1
$$;

revoke all on function public.get_setup_advice(text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.get_setup_advice(text, text, text, text, text, text, text, text) to authenticated;

-- ------------------------------------------------- car configuration ------

-- The signed-in user's Track / Car Configuration (the one the app uses),
-- in the same words as the app screen, or null if they haven't made one.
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

-- Saves it exactly as the app does: the user's configuration is updated in
-- place (or created), and the notes go to history_notes. Values must be the
-- app's options, so the two sides always agree.
create or replace function public.save_my_car_configuration(
  track_type text,
  surface text,
  weather text,
  engine_position text,
  aerofoils text,
  drive_type text,
  nickname text default null,
  notes text default null
)
returns jsonb
language plpgsql security invoker
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  latest uuid;
  v_name text := nullif(trim(coalesce(save_my_car_configuration.nickname, '')), '');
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

  update public.track_configurations c set
    track_type = save_my_car_configuration.track_type,
    surface_type = save_my_car_configuration.surface,
    weather_condition = save_my_car_configuration.weather,
    engine_position = save_my_car_configuration.engine_position,
    aerofoils = (save_my_car_configuration.aerofoils = 'Yes'),
    circuit_name = coalesce(v_name, save_my_car_configuration.track_type),
    extra_setup = coalesce(c.extra_setup, '{}'::jsonb)
      || jsonb_build_object('drive_type', save_my_car_configuration.drive_type)
  where c.user_id = uid;

  if not found then
    insert into public.track_configurations
      (user_id, track_type, surface_type, weather_condition, engine_position,
       aerofoils, circuit_name, extra_setup)
    values
      (uid, save_my_car_configuration.track_type, save_my_car_configuration.surface,
       save_my_car_configuration.weather, save_my_car_configuration.engine_position,
       save_my_car_configuration.aerofoils = 'Yes',
       coalesce(v_name, save_my_car_configuration.track_type),
       jsonb_build_object('drive_type', save_my_car_configuration.drive_type));
  end if;

  select c.id into latest from public.track_configurations c
  where c.user_id = uid order by c.created_at desc limit 1;

  -- Notes: null leaves them alone; '' clears them (history_notes has no
  -- delete policy, so an empty note is stored, which the app shows as blank).
  if save_my_car_configuration.notes is not null then
    insert into public.history_notes (user_id, source_type, source_id, note, updated_at)
    values (uid, 'track', 'track-' || latest, trim(save_my_car_configuration.notes), now())
    on conflict (user_id, source_type, source_id)
    do update set note = excluded.note, updated_at = excluded.updated_at;
  end if;

  return public.get_my_car_configuration();
end
$$;

revoke all on function public.get_my_car_configuration() from public, anon;
grant execute on function public.get_my_car_configuration() to authenticated;
revoke all on function public.save_my_car_configuration(text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.save_my_car_configuration(text, text, text, text, text, text, text, text) to authenticated;
