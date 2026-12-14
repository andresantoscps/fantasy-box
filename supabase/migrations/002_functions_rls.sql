-- helpers
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.app_admins where user_id = auth.uid());
$$;

create or replace function public.has_active_sub(uid uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from public.subscriptions s
    where s.user_id = uid and (
      (s.status = 'active' and coalesce(s.current_period_end, now()) >= now())
      or (s.status = 'trial' and s.trial_ends_at >= now())
    )
  ) or public.is_admin();
$$;

create or replace function public.my_athlete_id() returns uuid
language sql stable security definer set search_path = public as $$
  select id from public.athletes where user_id = auth.uid();
$$;

-- cadastro: cria atleta + assinatura trial; o primeiro usuário vira admin
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  g uuid;
begin
  begin g := nullif(m->>'gym_id','')::uuid; exception when others then g := null; end;
  if g is null and nullif(trim(m->>'new_gym_name'),'') is not null then
    insert into public.gyms (name, city, state, created_by)
    values (trim(m->>'new_gym_name'), nullif(m->>'new_gym_city',''), nullif(m->>'new_gym_state',''), new.id)
    returning id into g;
  end if;
  insert into public.athletes (user_id, full_name, gym_id, sex, birth_year)
  values (new.id,
          coalesce(nullif(m->>'full_name',''), split_part(new.email,'@',1)),
          g,
          nullif(m->>'sex',''),
          nullif(m->>'birth_year','')::int);
  insert into public.subscriptions (user_id, email) values (new.id, new.email)
  on conflict (user_id) do nothing;
  if not exists (select 1 from public.app_admins) then
    insert into public.app_admins (user_id) values (new.id);
  end if;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- resultado: grava o CT do atleta; envio de aluno entra como pendente
create or replace function public.results_set_gym() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.gym_id is null then
    select gym_id into new.gym_id from public.athletes where id = new.athlete_id;
  end if;
  if auth.uid() is not null and not public.is_admin() then
    new.status := 'pending';
    new.created_by := auth.uid();
  end if;
  return new;
end $$;
create trigger results_before_ins before insert or update on public.results
  for each row execute function public.results_set_gym();

-- desafio: só admin valida
create or replace function public.entries_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    new.validated := false;
    new.user_id := auth.uid();
    new.athlete_id := public.my_athlete_id();
  end if;
  return new;
end $$;
create trigger entries_before before insert or update on public.challenge_entries
  for each row execute function public.entries_guard();

-- fantasy: 5 atletas, capitão no time, máx. 3 do mesmo CT, mercado aberto, assinatura ativa
create or replace function public.save_squad(p_event uuid, p_athletes uuid[], p_captain uuid, p_name text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  sid uuid;
  maxgym int;
begin
  if auth.uid() is null then raise exception 'Faça login'; end if;
  if not public.has_active_sub() then raise exception 'Assinatura inativa: assine por R$ 4,99/mês para escalar'; end if;
  if not exists (select 1 from public.events where id = p_event and fantasy_open and status <> 'finished') then
    raise exception 'Mercado fechado para este evento';
  end if;
  if coalesce(array_length(p_athletes,1),0) <> 5 then raise exception 'Escale exatamente 5 atletas'; end if;
  if (select count(distinct x) from unnest(p_athletes) x) <> 5 then raise exception 'Atletas repetidos'; end if;
  if not (p_captain = any(p_athletes)) then raise exception 'O capitão precisa estar no time'; end if;
  select max(c) into maxgym from (
    select count(*) c from public.athletes where id = any(p_athletes) and gym_id is not null group by gym_id) t;
  if coalesce(maxgym,0) > 3 then raise exception 'Máximo de 3 atletas do mesmo CT'; end if;

  insert into public.fantasy_squads (user_id, event_id, captain_athlete_id, name, updated_at)
  values (auth.uid(), p_event, p_captain, p_name, now())
  on conflict (user_id, event_id) do update set captain_athlete_id = excluded.captain_athlete_id,
     name = coalesce(excluded.name, public.fantasy_squads.name), updated_at = now()
  returning id into sid;
  delete from public.fantasy_picks where squad_id = sid;
  insert into public.fantasy_picks (squad_id, athlete_id) select sid, unnest(p_athletes);
  return sid;
end $$;

-- admin: ativar assinatura por N meses (registra pagamento)
create or replace function public.admin_activate_sub(p_user uuid, p_months int default 1, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare base timestamptz;
begin
  if not public.is_admin() then raise exception 'Somente admin'; end if;
  select greatest(coalesce(current_period_end, now()), now()) into base from public.subscriptions where user_id = p_user;
  update public.subscriptions set status = 'active',
    current_period_end = coalesce(base, now()) + make_interval(months => p_months), updated_at = now()
  where user_id = p_user;
  insert into public.payments (user_id, amount_cents, months, note, created_by)
  values (p_user, 499 * p_months, p_months, p_note, auth.uid());
end $$;

-- ========== RLS ==========
alter table public.app_settings enable row level security;
alter table public.gyms enable row level security;
alter table public.athletes enable row level security;
alter table public.app_admins enable row level security;
alter table public.subscriptions enable row level security;
alter table public.payments enable row level security;
alter table public.events enable row level security;
alter table public.event_segments enable row level security;
alter table public.results enable row level security;
alter table public.result_splits enable row level security;
alter table public.fantasy_squads enable row level security;
alter table public.fantasy_picks enable row level security;
alter table public.goals enable row level security;
alter table public.challenges enable row level security;
alter table public.challenge_entries enable row level security;

create policy "settings leitura" on public.app_settings for select using (true);
create policy "settings admin" on public.app_settings for all using (public.is_admin()) with check (public.is_admin());

create policy "gyms leitura" on public.gyms for select using (true);
create policy "gyms criar" on public.gyms for insert to authenticated with check (true);
create policy "gyms admin upd" on public.gyms for update using (public.is_admin());
create policy "gyms admin del" on public.gyms for delete using (public.is_admin());

create policy "atletas leitura" on public.athletes for select using (true);
create policy "atletas admin" on public.athletes for all using (public.is_admin()) with check (public.is_admin());
create policy "atleta edita o seu" on public.athletes for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "admins leitura" on public.app_admins for select using (public.is_admin() or user_id = auth.uid());
create policy "admins gestao" on public.app_admins for all using (public.is_admin()) with check (public.is_admin());

create policy "sub propria" on public.subscriptions for select using (user_id = auth.uid() or public.is_admin());
create policy "sub admin" on public.subscriptions for all using (public.is_admin()) with check (public.is_admin());

create policy "pag proprio" on public.payments for select using (user_id = auth.uid() or public.is_admin());
create policy "pag admin" on public.payments for all using (public.is_admin()) with check (public.is_admin());

create policy "eventos leitura" on public.events for select using (true);
create policy "eventos admin" on public.events for all using (public.is_admin()) with check (public.is_admin());
create policy "segmentos leitura" on public.event_segments for select using (true);
create policy "segmentos admin" on public.event_segments for all using (public.is_admin()) with check (public.is_admin());

create policy "resultados leitura" on public.results for select
  using (status = 'validated' or public.is_admin() or created_by = auth.uid());
create policy "resultados admin" on public.results for all using (public.is_admin()) with check (public.is_admin());
create policy "atleta envia o seu" on public.results for insert to authenticated
  with check (athlete_id = public.my_athlete_id() and public.has_active_sub());

create policy "splits leitura" on public.result_splits for select using (
  exists (select 1 from public.results r where r.id = result_id and (r.status='validated' or public.is_admin() or r.created_by = auth.uid())));
create policy "splits admin" on public.result_splits for all using (public.is_admin()) with check (public.is_admin());
create policy "splits do proprio pendente" on public.result_splits for insert to authenticated with check (
  exists (select 1 from public.results r where r.id = result_id and r.created_by = auth.uid() and r.status='pending'));

create policy "squads leitura" on public.fantasy_squads for select using (true);
create policy "squads admin" on public.fantasy_squads for all using (public.is_admin()) with check (public.is_admin());
create policy "picks leitura" on public.fantasy_picks for select using (true);
create policy "picks admin" on public.fantasy_picks for all using (public.is_admin()) with check (public.is_admin());

create policy "metas proprias" on public.goals for select using (user_id = auth.uid() or public.is_admin());
create policy "metas criar" on public.goals for insert to authenticated with check (user_id = auth.uid() and public.has_active_sub());
create policy "metas editar" on public.goals for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "metas apagar" on public.goals for delete to authenticated using (user_id = auth.uid());

create policy "desafios leitura" on public.challenges for select using (true);
create policy "desafios admin" on public.challenges for all using (public.is_admin()) with check (public.is_admin());
create policy "entradas leitura" on public.challenge_entries for select using (true);
create policy "entradas criar" on public.challenge_entries for insert to authenticated
  with check (user_id = auth.uid() and public.has_active_sub());
create policy "entradas editar" on public.challenge_entries for update to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy "entradas apagar" on public.challenge_entries for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());
