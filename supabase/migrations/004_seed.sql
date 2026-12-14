-- ========== DADOS INICIAIS + DEMO ==========
insert into public.app_settings (key, value) values
  ('app_name', 'Rapina Fantasy Box'),
  ('price', '4,99'),
  ('trial_days', '7'),
  ('pix_key', ''),
  ('payment_link', ''),
  ('support_whatsapp', '')
on conflict (key) do nothing;

insert into public.gyms (name, slug, city, state) values
  ('Rapina CT', 'rapina-ct', 'Valinhos', 'SP'),
  ('Iron Box Campinas (demo)', 'iron-box-demo', 'Campinas', 'SP'),
  ('Vinhedo Strength (demo)', 'vinhedo-strength-demo', 'Vinhedo', 'SP')
on conflict (slug) do nothing;

-- Eventos
insert into public.events (name, slug, kind, event_date, location, description, gym_id, divisions, rx_vest_m, rx_vest_f, status, fantasy_open)
select 'Murph Rapina — Teste', 'murph-rapina-teste', 'murph', date '2026-12-13', 'Rapina CT · Valinhos/SP',
       '1 milha de corrida, 100 pull-ups, 200 push-ups, 300 air squats e 1 milha de corrida. RX com colete (9 kg masc. / 6 kg fem.). Evento de teste com atletas demo.',
       id, '{RX,Scaled}', 9, 6, 'finished', false from public.gyms where slug = 'rapina-ct'
on conflict (slug) do nothing;

insert into public.events (name, slug, kind, event_date, location, description, gym_id, divisions, rx_vest_m, rx_vest_f, status, fantasy_open)
select 'Murph Rapina 2027', 'murph-rapina-2027', 'murph', date '2027-05-31', 'Rapina CT · Valinhos/SP',
       'Memorial Day Murph. 1 milha, 100 pull-ups, 200 push-ups, 300 air squats, 1 milha. Pode particionar o meio. RX com colete 9 kg / 6 kg.',
       id, '{RX,Scaled}', 9, 6, 'upcoming', true from public.gyms where slug = 'rapina-ct'
on conflict (slug) do nothing;

insert into public.events (name, slug, kind, event_date, location, description, gym_id, divisions, rx_vest_m, rx_vest_f, status, fantasy_open)
select 'Hyrox Simulado Rapina', 'hyrox-simulado-rapina', 'hyrox', date '2027-03-20', 'Rapina CT · Valinhos/SP',
       '8 × 1 km de corrida intercalados com SkiErg, Sled Push, Sled Pull, Burpee Broad Jump, Remo, Farmers Carry, Sandbag Lunges e Wall Balls.',
       id, '{Pro,Open}', 0, 0, 'upcoming', true from public.gyms where slug = 'rapina-ct'
on conflict (slug) do nothing;

-- Segmentos Murph
insert into public.event_segments (event_id, position, name, target)
select e.id, s.pos, s.name, s.target
from public.events e
cross join (values (1,'Corrida 1','1 milha (1,6 km)'),(2,'Pull-ups','100 reps'),(3,'Push-ups','200 reps'),
                   (4,'Air squats','300 reps'),(5,'Corrida 2','1 milha (1,6 km)')) s(pos,name,target)
where e.kind = 'murph'
on conflict (event_id, position) do nothing;

-- Segmentos Hyrox
insert into public.event_segments (event_id, position, name, target)
select e.id, s.pos, s.name, s.target
from public.events e
cross join (values (1,'Run 1','1 km'),(2,'SkiErg','1000 m'),(3,'Run 2','1 km'),(4,'Sled Push','50 m'),
                   (5,'Run 3','1 km'),(6,'Sled Pull','50 m'),(7,'Run 4','1 km'),(8,'Burpee Broad Jump','80 m'),
                   (9,'Run 5','1 km'),(10,'Remo','1000 m'),(11,'Run 6','1 km'),(12,'Farmers Carry','200 m'),
                   (13,'Run 7','1 km'),(14,'Sandbag Lunges','100 m'),(15,'Run 8','1 km'),(16,'Wall Balls','100 reps')) s(pos,name,target)
where e.kind = 'hyrox'
on conflict (event_id, position) do nothing;

-- Atletas demo
with names(n, sex, gym, yr) as (values
  ('Lucas Ferreira','M','rapina-ct',1992),('Rafael Souza','M','rapina-ct',1988),('Bruno Almeida','M','rapina-ct',1979),
  ('Thiago Lima','M','iron-box-demo',1995),('Gustavo Rocha','M','iron-box-demo',1985),('Felipe Martins','M','vinhedo-strength-demo',1990),
  ('Diego Carvalho','M','vinhedo-strength-demo',1975),('Marcos Ribeiro','M','rapina-ct',1983),('Pedro Gomes','M','iron-box-demo',1999),
  ('André Costa','M','vinhedo-strength-demo',1981),('Vinicius Prado','M','rapina-ct',1997),('Caio Mendes','M','iron-box-demo',1987),
  ('Juliana Alves','F','rapina-ct',1993),('Camila Santos','F','rapina-ct',1989),('Fernanda Dias','F','iron-box-demo',1996),
  ('Mariana Lopes','F','iron-box-demo',1980),('Patrícia Nunes','F','vinhedo-strength-demo',1977),('Beatriz Freitas','F','vinhedo-strength-demo',1998),
  ('Larissa Pinto','F','rapina-ct',1991),('Renata Barros','F','iron-box-demo',1984),('Aline Moraes','F','rapina-ct',1986),
  ('Gabriela Teixeira','F','vinhedo-strength-demo',1994),('Carla Vieira','F','rapina-ct',1972),('Natália Cunha','F','iron-box-demo',2000)
)
insert into public.athletes (full_name, sex, gym_id, birth_year, is_demo)
select n, sex, g.id, yr, true from names join public.gyms g on g.slug = names.gym
where not exists (select 1 from public.athletes a where a.full_name = names.n and a.is_demo);

-- Resultados demo do Murph Teste (com splits)
do $$
declare
  ev uuid; a record; rid uuid; seg record;
  base int; div text; vest numeric; tot int; sp int; k int := 0;
begin
  select id into ev from public.events where slug = 'murph-rapina-teste';
  if exists (select 1 from public.results where event_id = ev) then return; end if;
  for a in select * from public.athletes where is_demo order by full_name loop
    k := k + 1;
    div := case when k % 4 = 0 then 'Scaled' else 'RX' end;
    vest := case when div = 'RX' then (case when a.sex = 'F' then 6 else 9 end) else 0 end;
    insert into public.results (event_id, athlete_id, division, vest_kg, total_seconds, status)
    values (ev, a.id, div, vest, 1, 'validated') returning id into rid;
    tot := 0;
    for seg in select * from public.event_segments where event_id = ev order by position loop
      base := case seg.position when 1 then 480 when 2 then 600 when 3 then 780 when 4 then 600 else 540 end;
      sp := base + ((hashtext(a.full_name || seg.name) & 2147483647) % (base * 6 / 10))
                 + case when a.sex = 'F' then base / 10 else 0 end
                 - case when div = 'Scaled' then base / 8 else 0 end;
      insert into public.result_splits (result_id, segment_id, seconds) values (rid, seg.id, sp);
      tot := tot + sp;
    end loop;
    update public.results set total_seconds = tot + 45 where id = rid;
  end loop;
end $$;

-- Desafios
insert into public.challenges (title, description, gym_id, starts_on, ends_on, points, metric)
select 'Semana 100 burpees', '100 burpees por dia durante 7 dias. Registre e o coach valida.', id, date '2026-12-14', date '2026-12-21', 50, 'dias completos'
from public.gyms where slug = 'rapina-ct'
and not exists (select 1 from public.challenges where title = 'Semana 100 burpees');

insert into public.challenges (title, description, gym_id, starts_on, ends_on, points, metric)
select 'Murph de treino em menos de 60 min', 'Faça um Murph de treino (com ou sem colete) abaixo de 60 minutos até o fim de janeiro.', null, date '2026-12-14', date '2027-01-31', 80, 'tempo'
where not exists (select 1 from public.challenges where title = 'Murph de treino em menos de 60 min');
