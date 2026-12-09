create or replace function public.game_claim_daily_bonus()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_state jsonb;
  v_today text := to_char(timezone('utc', now())::date, 'YYYY-MM-DD');
  v_yesterday text := to_char((timezone('utc', now())::date - 1), 'YYYY-MM-DD');
  v_last_date text;
  v_streak integer;
  v_streak_bonus numeric;
  v_reward numeric;
  v_coins numeric;
  v_xp bigint;
begin
  if v_uid is null then raise exception 'É necessário entrar na conta.'; end if;

  insert into public.game_state(user_id, state, updated_at)
  values (v_uid, jsonb_build_object('coins',1000,'items','[]'::jsonb,'wins',0,'level',1,'history','[]'::jsonb), now())
  on conflict (user_id) do nothing;

  select coalesce(state, '{}'::jsonb) into v_state
  from public.game_state where user_id=v_uid for update;

  v_last_date := coalesce(v_state->>'dailyBonus','');
  if v_last_date = v_today then
    raise exception 'Bônus diário já coletado!';
  end if;

  if v_last_date = v_yesterday then
    v_streak := least(365, greatest(0, coalesce(nullif(v_state->>'dailyStreak','')::integer,0)) + 1);
  else
    v_streak := 1;
  end if;

  v_streak_bonus := least(250, greatest(0, (v_streak - 1) * 25));
  v_reward := 250 + v_streak_bonus;
  v_coins := greatest(0, coalesce(nullif(v_state->>'coins','')::numeric,1000)) + v_reward;
  if v_coins > 9000000000000000 then raise exception 'Saldo máximo excedido.'; end if;
  v_xp := greatest(0, coalesce(nullif(v_state#>>'{progress,xp}','')::bigint,0)) + 10;

  v_state := jsonb_set(v_state,'{coins}',to_jsonb(v_coins),true);
  v_state := jsonb_set(v_state,'{dailyBonus}',to_jsonb(v_today),true);
  v_state := jsonb_set(v_state,'{dailyStreak}',to_jsonb(v_streak),true);
  v_state := jsonb_set(v_state,'{dailyBonusReward}',to_jsonb(v_reward),true);
  v_state := jsonb_set(v_state,'{progress}',jsonb_set(coalesce(v_state->'progress','{}'::jsonb),'{xp}',to_jsonb(v_xp),true),true);
  v_state := jsonb_set(v_state,'{level}',to_jsonb(greatest(1,1+(v_xp/250)::bigint)),true);
  v_state := jsonb_set(v_state,'{history}',jsonb_build_array('Bônus diário: +'||v_reward::text||' moedas · sequência de '||v_streak||' dia(s) · +10 XP.') || coalesce(v_state->'history','[]'::jsonb),true);

  update public.game_state set state=v_state, updated_at=now() where user_id=v_uid;
  return v_state;
end;
$$;

revoke all on function public.game_claim_daily_bonus() from public, anon;
grant execute on function public.game_claim_daily_bonus() to authenticated;
