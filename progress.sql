-- XP and ranks live on the server. The game can only READ them. Run once.
begin;
create table public.player_progress (
  user_id uuid primary key references auth.users(id) on delete cascade,
  xp integer not null default 0 check (xp >= 0),
  matches integer not null default 0,
  wins integer not null default 0,
  friends integer not null default 0
);
create table public.match_results (
  user_id uuid not null references auth.users(id) on delete cascade,
  match_id text not null,
  primary key (user_id, match_id)
);
-- only a future match server may call this, never the phone
create function public.grant_match(p_user uuid, p_match text, p_won boolean, p_friends boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  insert into public.match_results values (p_user, p_match) on conflict do nothing;
  if not found then return false; end if;
  insert into public.player_progress as p (user_id, xp, matches, wins, friends)
  values (p_user, case when p_won then 150 else 50 end, 1, p_won::int, p_friends::int)
  on conflict (user_id) do update set xp = p.xp + excluded.xp, matches = p.matches + 1,
    wins = p.wins + excluded.wins, friends = p.friends + excluded.friends;
  return true;
end $$;
alter table public.player_progress enable row level security;
alter table public.match_results enable row level security;
revoke all on public.player_progress, public.match_results from public, anon, authenticated;
grant select on public.player_progress to authenticated;
create policy own_progress on public.player_progress for select to authenticated using (user_id = auth.uid());
revoke execute on function public.grant_match(uuid, text, boolean, boolean) from public, anon, authenticated;
grant execute on function public.grant_match(uuid, text, boolean, boolean) to service_role;
commit;
