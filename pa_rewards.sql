-- PA after a match between phones: win +100, loss +50, at most 1000 a day (UTC). Safe to run again.
begin;
create table if not exists public.match_rewards (
  user_id uuid not null references auth.users(id) on delete cascade,
  match_id uuid not null,
  won boolean not null,
  amount integer not null check (amount >= 0),
  created_at timestamptz not null default now(),
  primary key (user_id, match_id)
);
alter table public.match_rewards enable row level security;
revoke all on public.match_rewards from public, anon, authenticated;

create or replace function public.claim_match_reward(p_match uuid, p_won boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  have integer;
  today integer;
  reward integer;
  old public.match_rewards;
begin
  if me is null then return jsonb_build_object('ok', false, 'error', 'not_signed_in'); end if;
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    return jsonb_build_object('ok', false, 'error', 'guest');
  end if;
  if p_match is null or p_won is null then return jsonb_build_object('ok', false, 'error', 'bad_request'); end if;
  if not public.allow_call(me, 'match_reward', 10) then
    return jsonb_build_object('ok', false, 'error', 'too_many_requests');
  end if;
  -- the wallet is locked first, so two calls at once cannot pass the daily limit
  select coins into have from public.wallets where user_id = me for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_wallet'); end if;

  -- the same match sent again (lost connection): nothing is added twice
  select * into old from public.match_rewards where user_id = me and match_id = p_match;
  if found then
    return jsonb_build_object('ok', true, 'amount', old.amount, 'coins', have, 'repeated', true);
  end if;

  select coalesce(sum(amount), 0) into today from public.match_rewards
    where user_id = me and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  reward := greatest(0, least(case when p_won then 100 else 50 end, 1000 - today));

  insert into public.match_rewards (user_id, match_id, won, amount) values (me, p_match, p_won, reward);
  if reward > 0 then
    insert into public.ledger (user_id, kind, amount, reason, op_id, balance_before, balance_after)
    values (me, 'add', reward, case when p_won then 'match win' else 'match loss' end,
      'match:' || me || ':' || p_match, have, have + reward);
    update public.wallets set coins = have + reward, updated_at = now() where user_id = me;
  end if;
  return jsonb_build_object('ok', true, 'amount', reward, 'coins', have + reward, 'repeated', false);
end $$;
revoke execute on function public.claim_match_reward(uuid, boolean) from public, anon;
grant execute on function public.claim_match_reward(uuid, boolean) to authenticated;
commit;
