-- ========== VIEWS DE RANKING ==========
create or replace view public.v_results with (security_invoker = on) as
select r.id, r.event_id, e.name as event_name, e.kind, e.event_date,
       r.athlete_id, a.full_name, a.nickname, a.sex, a.birth_year, a.user_id,
       case when a.birth_year is null then null
            when extract(year from coalesce(e.event_date, now()))::int - a.birth_year < 35 then '18-34'
            when extract(year from coalesce(e.event_date, now()))::int - a.birth_year < 45 then '35-44'
            else '45+' end as age_group,
       r.gym_id, g.name as gym_name, r.division, r.vest_kg,
       (coalesce(r.vest_kg,0) >= case when a.sex = 'F' then coalesce(e.rx_vest_f,0) else coalesce(e.rx_vest_m,0) end
        and coalesce(r.vest_kg,0) > 0) as full_vest,
       r.total_seconds, r.notes,
       rank() over (partition by r.event_id, r.division, a.sex order by r.total_seconds) as pos,
       count(*) over (partition by r.event_id, r.division, a.sex) as n_cat,
       round(1000.0 * min(r.total_seconds) over (partition by r.event_id, r.division, a.sex) / r.total_seconds
             * case when r.division = e.divisions[1] then 1 else 0.8 end)::int as points
from public.results r
join public.athletes a on a.id = r.athlete_id
join public.events e on e.id = r.event_id
left join public.gyms g on g.id = r.gym_id
where r.status = 'validated';

create or replace view public.v_splits with (security_invoker = on) as
select s.result_id, r.event_id, s.segment_id, es.position, es.name as segment_name, es.target,
       s.seconds, s.load_kg, r.athlete_id, a.full_name, a.sex, r.division, r.vest_kg,
       r.gym_id, g.name as gym_name
from public.result_splits s
join public.results r on r.id = s.result_id and r.status = 'validated'
join public.event_segments es on es.id = s.segment_id
join public.athletes a on a.id = r.athlete_id
left join public.gyms g on g.id = r.gym_id
where s.seconds is not null;

create or replace view public.v_gym_ranking with (security_invoker = on) as
select event_id, gym_id, gym_name,
       count(*) as atletas,
       sum(points) filter (where rn <= 5) as pontos,
       min(total_seconds) as melhor_tempo,
       round(avg(total_seconds))::int as tempo_medio
from (select v.*, row_number() over (partition by event_id, gym_id order by points desc) rn
      from public.v_results v where gym_id is not null) t
group by event_id, gym_id, gym_name;

create or replace view public.v_fantasy_ranking with (security_invoker = on) as
select sq.id as squad_id, sq.event_id, sq.user_id,
       coalesce(nullif(sq.name,''), 'Time de ' || split_part(a.full_name,' ',1)) as squad_name,
       a.full_name as owner_name, a.gym_id as owner_gym_id, g.name as owner_gym_name,
       sq.captain_athlete_id,
       coalesce(sum(case when p.athlete_id = sq.captain_athlete_id then vr.points * 2 else vr.points end), 0)::int as points,
       count(vr.id) as athletes_scored
from public.fantasy_squads sq
left join public.athletes a on a.user_id = sq.user_id
left join public.gyms g on g.id = a.gym_id
left join public.fantasy_picks p on p.squad_id = sq.id
left join public.v_results vr on vr.athlete_id = p.athlete_id and vr.event_id = sq.event_id
group by sq.id, sq.event_id, sq.user_id, sq.name, a.full_name, a.gym_id, g.name, sq.captain_athlete_id;

-- Temporada: eventos + desafios validados + 20 pts por meta batida
create or replace function public.season_ranking()
returns table (athlete_id uuid, full_name text, sex text, gym_id uuid, gym_name text,
               pts_eventos int, pts_desafios int, pts_metas int, total int, eventos int)
language sql stable security definer set search_path = public as $$
  select a.id, a.full_name, a.sex, a.gym_id, g.name,
         coalesce(ev.pts,0)::int, coalesce(ch.pts,0)::int, (coalesce(gl.n,0) * 20)::int,
         (coalesce(ev.pts,0) + coalesce(ch.pts,0) + coalesce(gl.n,0) * 20)::int,
         coalesce(ev.n,0)::int
  from public.athletes a
  left join public.gyms g on g.id = a.gym_id
  left join (select athlete_id, sum(points) pts, count(*) n from public.v_results group by athlete_id) ev on ev.athlete_id = a.id
  left join (select ce.athlete_id, sum(c.points) pts from public.challenge_entries ce
             join public.challenges c on c.id = ce.challenge_id where ce.validated group by ce.athlete_id) ch on ch.athlete_id = a.id
  left join (select user_id, count(*) n from public.goals where achieved_at is not null group by user_id) gl on gl.user_id = a.user_id
  where coalesce(ev.pts,0) + coalesce(ch.pts,0) + coalesce(gl.n,0) > 0
  order by 9 desc;
$$;
