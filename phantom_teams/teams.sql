-- Phantom Teams: real rooms and server-side health. Run once, after schema.sql.
begin;
create table public.game_settings (
  id boolean primary key default true check (id),
  damage integer not null default 20 check (damage between 1 and 100),
  friendly_fire boolean not null default false
);
insert into public.game_settings default values;
create table public.rooms (
  code text primary key,
  mode text not null check (mode in ('teams','ffa')),
  host uuid not null,
  size integer not null check (size between 2 and 12),
  created_at timestamptz not null default now()
);
create table public.room_players (
  code text not null references public.rooms(code) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  team integer not null,
  hp integer not null default 100 check (hp between 0 and 100),
  seen timestamptz not null default now(),
  last_shot timestamptz not null default 'epoch',
  primary key (code, user_id)
);
create table public.shots (
  shooter uuid not null,
  shot_id uuid not null,
  result jsonb not null,
  primary key (shooter, shot_id)
);
alter table public.game_settings enable row level security;
alter table public.rooms enable row level security;
alter table public.room_players enable row level security;
alter table public.shots enable row level security;
revoke all on public.game_settings, public.rooms, public.room_players, public.shots from public, anon, authenticated;

create function public.join_room(p_code text, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); r public.rooms; n integer; t integer;
begin
  if me is null then return jsonb_build_object('error', 'not_signed_in'); end if;
  if not public.allow_call(me, 'join', 10) then return jsonb_build_object('error', 'too_many_requests'); end if;
  select * into r from public.rooms where code = upper(p_code) and created_at > now() - interval '6 hours' for update;
  if not found then return jsonb_build_object('error', 'no_room'); end if;
  if not exists (select 1 from public.room_players where code = r.code and user_id = me) then
    select count(*) into n from public.room_players where code = r.code;
    if n >= r.size then return jsonb_build_object('error', 'full'); end if;
    -- teams: the smaller team; free for all: everyone alone
    if r.mode = 'teams' then
      select case when count(*) filter (where team = 1) <= count(*) filter (where team = 2) then 1 else 2 end
        into t from public.room_players where code = r.code;
    else t := n + 1;
      while exists (select 1 from public.room_players where code = r.code and team = t) loop t := t + 1; end loop;
    end if;
    insert into public.room_players (code, user_id, name, team)
    values (r.code, me, left(coalesce(nullif(trim(p_name), ''), 'PLAYER'), 16), t);
  end if;
  return jsonb_build_object('code', r.code);
end $$;

create function public.create_room(p_mode text, p_size integer, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); c text;
begin
  if me is null then return jsonb_build_object('error', 'not_signed_in'); end if;
  if not public.allow_call(me, 'create', 5) then return jsonb_build_object('error', 'too_many_requests'); end if;
  c := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
  insert into public.rooms (code, mode, host, size) values (c, p_mode, me, p_size);
  return public.join_room(c, p_name);
end $$;

-- the players of MY room only; asking also tells the server I am still here
create function public.room_state(p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  update public.room_players set seen = now() where code = p_code and user_id = me;
  if not found then return jsonb_build_object('error', 'not_in_room'); end if;
  return jsonb_build_object(
    'host', (select host = me from public.rooms where code = p_code),
    'players', (select jsonb_agg(jsonb_build_object('id', user_id, 'name', name, 'team', team,
        'hp', hp, 'me', user_id = me, 'online', seen > now() - interval '10 seconds') order by team, name)
      from public.room_players where code = p_code));
end $$;

-- the server decides the damage; the phone only says whom it hit
create function public.hit(p_code text, p_target uuid, p_shot uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); a public.room_players; b public.room_players;
  s public.game_settings; old jsonb; res jsonb;
begin
  if me is null or p_target is null or p_shot is null then return jsonb_build_object('error', 'bad_request'); end if;
  -- one hit at a time in a room
  perform 1 from public.rooms where code = p_code for update;
  select result into old from public.shots where shooter = me and shot_id = p_shot;
  if found then return old; end if;
  if p_target = me then return jsonb_build_object('error', 'self'); end if;
  select * into a from public.room_players where code = p_code and user_id = me;
  if not found then return jsonb_build_object('error', 'not_in_room'); end if;
  select * into b from public.room_players where code = p_code and user_id = p_target;
  if not found then return jsonb_build_object('error', 'not_in_room'); end if;
  select * into s from public.game_settings;
  if a.hp = 0 then return jsonb_build_object('error', 'you_are_out'); end if;
  if b.hp = 0 then return jsonb_build_object('error', 'target_out'); end if;
  if b.seen < now() - interval '10 seconds' then return jsonb_build_object('error', 'target_offline'); end if;
  if a.team = b.team and not s.friendly_fire then return jsonb_build_object('error', 'same_team'); end if;
  if a.last_shot > now() - interval '200 milliseconds' then return jsonb_build_object('error', 'too_fast'); end if;
  update public.room_players set last_shot = now() where code = p_code and user_id = me;
  update public.room_players set hp = greatest(hp - s.damage, 0) where code = p_code and user_id = p_target;
  res := jsonb_build_object('hp', greatest(b.hp - s.damage, 0));
  insert into public.shots values (me, p_shot, res);
  return res;
end $$;

create function public.restart_room(p_code text) returns void
language sql security definer set search_path = '' as $$
  update public.room_players p set hp = 100 from public.rooms r
  where r.code = p_code and r.host = auth.uid() and p.code = r.code
$$;
create function public.leave_room(p_code text) returns void
language sql security definer set search_path = '' as $$
  delete from public.room_players where code = p_code and user_id = auth.uid()
$$;
revoke execute on function public.join_room(text,text), public.create_room(text,integer,text), public.room_state(text),
  public.hit(text,uuid,uuid), public.restart_room(text), public.leave_room(text) from public, anon, authenticated;
grant execute on function public.join_room(text,text), public.create_room(text,integer,text), public.room_state(text),
  public.hit(text,uuid,uuid), public.restart_room(text), public.leave_room(text) to authenticated;
commit;
