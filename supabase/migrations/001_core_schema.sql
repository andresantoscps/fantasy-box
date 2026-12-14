-- ========== CONFIG ==========
create table public.app_settings (
  key text primary key,
  value text,
  updated_at timestamptz default now()
);

-- ========== CTs / ATLETAS ==========
create table public.gyms (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text unique,
  city text,
  state text,
  logo_url text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz default now()
);

create table public.athletes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users(id) on delete set null,
  full_name text not null,
  nickname text,
  gym_id uuid references public.gyms(id) on delete set null,
  sex text check (sex in ('M','F')),
  birth_year int check (birth_year between 1930 and 2020),
  is_demo boolean default false,
  created_at timestamptz default now()
);
create index on public.athletes (gym_id);
create index on public.athletes (lower(full_name));

create table public.app_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz default now()
);

-- ========== ASSINATURA ==========
create table public.subscriptions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  status text not null default 'trial' check (status in ('trial','active','past_due','canceled')),
  price_cents int not null default 499,
  trial_ends_at timestamptz default (now() + interval '7 days'),
  current_period_end timestamptz,
  provider text default 'manual',
  provider_ref text,
  updated_at timestamptz default now()
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  amount_cents int not null default 499,
  paid_at timestamptz default now(),
  months int default 1,
  method text default 'pix',
  note text,
  created_by uuid references auth.users(id) on delete set null
);

-- ========== EVENTOS ==========
create table public.events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text unique,
  kind text not null default 'murph' check (kind in ('murph','hyrox','wod','competicao')),
  event_date date,
  location text,
  description text,
  gym_id uuid references public.gyms(id) on delete set null,
  divisions text[] not null default '{RX,Scaled}',
  rx_vest_m numeric default 9,
  rx_vest_f numeric default 6,
  status text not null default 'upcoming' check (status in ('upcoming','live','finished')),
  fantasy_open boolean not null default true,
  created_at timestamptz default now()
);

create table public.event_segments (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  position int not null,
  name text not null,
  target text,
  unique (event_id, position)
);

create table public.results (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events(id) on delete cascade,
  athlete_id uuid not null references public.athletes(id) on delete cascade,
  gym_id uuid references public.gyms(id) on delete set null,
  division text not null default 'RX',
  vest_kg numeric default 0,
  total_seconds int not null check (total_seconds > 0),
  status text not null default 'validated' check (status in ('validated','pending','rejected')),
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz default now(),
  unique (event_id, athlete_id)
);
create index on public.results (event_id, division);

create table public.result_splits (
  result_id uuid not null references public.results(id) on delete cascade,
  segment_id uuid not null references public.event_segments(id) on delete cascade,
  seconds int check (seconds > 0),
  load_kg numeric,
  primary key (result_id, segment_id)
);

-- ========== FANTASY ==========
create table public.fantasy_squads (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  event_id uuid not null references public.events(id) on delete cascade,
  name text,
  captain_athlete_id uuid references public.athletes(id) on delete set null,
  updated_at timestamptz default now(),
  unique (user_id, event_id)
);

create table public.fantasy_picks (
  squad_id uuid not null references public.fantasy_squads(id) on delete cascade,
  athlete_id uuid not null references public.athletes(id) on delete cascade,
  primary key (squad_id, athlete_id)
);

-- ========== METAS / DESAFIOS ==========
create table public.goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('peso','treino','competicao','pr')),
  title text not null,
  unit text,
  start_value numeric,
  target_value numeric,
  current_value numeric,
  lower_is_better boolean default false,
  deadline date,
  achieved_at timestamptz,
  created_at timestamptz default now()
);

create table public.challenges (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  gym_id uuid references public.gyms(id) on delete set null,
  starts_on date,
  ends_on date,
  points int not null default 50,
  metric text,
  created_at timestamptz default now()
);

create table public.challenge_entries (
  id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null references public.challenges(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  athlete_id uuid references public.athletes(id) on delete cascade,
  value text,
  validated boolean not null default false,
  created_at timestamptz default now(),
  unique (challenge_id, user_id)
);
