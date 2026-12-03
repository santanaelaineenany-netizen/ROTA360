-- =====================================================================
--  ROTA360 — Banco de dados para Supabase (PostgreSQL)
--
--  ONDE COLAR: Supabase > seu projeto > SQL Editor > "New query"
--              cole TODO este arquivo e clique em "Run".
--
--  Pode ser executado mais de uma vez sem apagar dados.
--  Cada motorista (usuário logado) só enxerga e altera os próprios
--  registros, garantido pelo Row Level Security (RLS).
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1) Função que atualiza "updated_at" sozinha em toda alteração
-- ---------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;


-- ---------------------------------------------------------------------
-- 2) Cadastro do motorista e do veículo (1 linha por usuário)
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  user_id        uuid primary key default auth.uid()
                 references auth.users (id) on delete cascade,
  driver         text,            -- nome do motorista
  fleet          text,            -- número da frota
  brand          text,            -- marca do caminhão
  model          text,
  year           text,
  color          text,
  truck_plate    text,
  trailer        text,            -- tipo de carreta
  trailer_plate  text,
  odo            numeric(12,1),   -- quilometragem atual
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);


-- ---------------------------------------------------------------------
-- 3) Viagens
--    O "id" é gerado pelo próprio app (funciona offline).
--    Paradas e fretes de cada viagem ficam em colunas JSON.
-- ---------------------------------------------------------------------
create table if not exists public.trips (
  user_id       uuid not null default auth.uid()
                references auth.users (id) on delete cascade,
  id            text not null,
  origin        text not null,
  destination   text not null,
  date          date not null,                  -- data de saída
  time          time,                           -- horário de saída
  odo_start     numeric(12,1) not null,         -- km inicial
  odo_end       numeric(12,1),                  -- km final
  freight       numeric(12,2) not null default 0,
  notes         text,
  stops         jsonb not null default '[]'::jsonb,  -- [{name, date}]
  freights      jsonb not null default '[]'::jsonb,  -- [{amount, label}]
  expenses      jsonb not null default '[]'::jsonb,
  arrival_date  date,
  arrival_time  time,
  closed_at     timestamptz,                    -- preenchido ao encerrar
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  primary key (user_id, id)
);
create index if not exists trips_date_idx on public.trips (user_id, date);


-- ---------------------------------------------------------------------
-- 4) Abastecimentos
-- ---------------------------------------------------------------------
create table if not exists public.fuel (
  user_id     uuid not null default auth.uid()
              references auth.users (id) on delete cascade,
  id          text not null,
  date        date not null,
  odo         numeric(12,1) not null,
  liters      numeric(10,2) not null,
  amount      numeric(12,2) not null,
  station     text,
  trip_id     text,            -- viagem relacionada (opcional)
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  primary key (user_id, id)
);
create index if not exists fuel_date_idx on public.fuel (user_id, date);
create index if not exists fuel_trip_idx on public.fuel (user_id, trip_id);


-- ---------------------------------------------------------------------
-- 5) Despesas e pedágios
-- ---------------------------------------------------------------------
create table if not exists public.expenses (
  user_id      uuid not null default auth.uid()
               references auth.users (id) on delete cascade,
  id           text not null,
  date         date not null,
  odo          numeric(12,1),
  category     text not null,  -- Pedágio, Mecânica, Elétrica, Pneus, Alimentação, Outros gastos
  amount       numeric(12,2) not null,
  trip_id      text,
  description  text,
  notes        text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  primary key (user_id, id)
);
create index if not exists expenses_date_idx on public.expenses (user_id, date);
create index if not exists expenses_trip_idx on public.expenses (user_id, trip_id);


-- ---------------------------------------------------------------------
-- 6) Manutenções
-- ---------------------------------------------------------------------
create table if not exists public.maintenance (
  user_id     uuid not null default auth.uid()
              references auth.users (id) on delete cascade,
  id          text not null,
  type        text not null,    -- serviço (ex.: troca de óleo)
  date        date not null,
  odo         numeric(12,1) not null,
  amount      numeric(12,2),
  provider    text,             -- oficina / prestador
  next_odo    numeric(12,1),    -- próxima manutenção (km)
  next_date   date,             -- próxima manutenção (data)
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  primary key (user_id, id)
);
create index if not exists maintenance_date_idx on public.maintenance (user_id, date);


-- ---------------------------------------------------------------------
-- 7) Segurança: RLS + gatilho de updated_at + permissões
--    Usuário logado só acessa linhas em que user_id = ele mesmo.
--    Visitantes não logados (anon) não acessam nada.
-- ---------------------------------------------------------------------
do $$
declare
  t text;
begin
  foreach t in array array['profiles', 'trips', 'fuel', 'expenses', 'maintenance'] loop
    execute format('alter table public.%I enable row level security', t);

    execute format('drop policy if exists "dono_le" on public.%I', t);
    execute format('drop policy if exists "dono_insere" on public.%I', t);
    execute format('drop policy if exists "dono_altera" on public.%I', t);
    execute format('drop policy if exists "dono_exclui" on public.%I', t);

    execute format('create policy "dono_le" on public.%I for select to authenticated
                    using ((select auth.uid()) = user_id)', t);
    execute format('create policy "dono_insere" on public.%I for insert to authenticated
                    with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "dono_altera" on public.%I for update to authenticated
                    using ((select auth.uid()) = user_id)
                    with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "dono_exclui" on public.%I for delete to authenticated
                    using ((select auth.uid()) = user_id)', t);

    execute format('drop trigger if exists set_updated_at on public.%I', t);
    execute format('create trigger set_updated_at before update on public.%I
                    for each row execute function public.set_updated_at()', t);

    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end
$$;


-- ---------------------------------------------------------------------
-- 8) Visões prontas para relatórios (consultar no Table Editor / SQL)
--    security_invoker = true faz a visão respeitar o RLS do usuário.
-- ---------------------------------------------------------------------

-- Resumo por viagem
create or replace view public.trip_summary
with (security_invoker = true) as
select
  t.user_id,
  t.id                                   as trip_id,
  t.origin,
  t.destination,
  t.date,
  t.arrival_date,
  (t.closed_at is not null)              as closed,
  greatest(coalesce(t.odo_end, t.odo_start) - t.odo_start, 0) as km,
  coalesce(fr.total, 0)                  as freight_total,
  coalesce(fu.cost, 0)                   as fuel_cost,
  coalesce(fu.liters, 0)                 as liters,
  coalesce(ex.cost, 0)                   as expense_cost,
  coalesce(fr.total, 0) - coalesce(fu.cost, 0) - coalesce(ex.cost, 0) as result,
  case
    when coalesce(fu.liters, 0) > 0 and t.odo_end is not null
    then round((t.odo_end - t.odo_start) / fu.liters, 2)
  end                                    as km_per_liter
from public.trips t
left join lateral (
  select sum((f ->> 'amount')::numeric) as total
  from jsonb_array_elements(t.freights) f
) fr on true
left join lateral (
  select sum(x.amount) as cost, sum(x.liters) as liters
  from public.fuel x
  where x.user_id = t.user_id and x.trip_id = t.id
) fu on true
left join lateral (
  select sum(x.amount) as cost
  from public.expenses x
  where x.user_id = t.user_id and x.trip_id = t.id
) ex on true;

-- Resumo mensal (mesma lógica do app: viagens encerradas pela data de saída;
-- abastecimentos, despesas e manutenções pela data do lançamento)
create or replace view public.monthly_summary
with (security_invoker = true) as
with ev as (
  select user_id,
         date_trunc('month', date)::date as month,
         1 as trips,
         greatest(coalesce(odo_end, odo_start) - odo_start, 0) as km,
         (select coalesce(sum((f ->> 'amount')::numeric), 0)
            from jsonb_array_elements(freights) f) as freight,
         0::numeric as fuel_cost, 0::numeric as liters, 0::numeric as expense_cost
  from public.trips
  where closed_at is not null
  union all
  select user_id, date_trunc('month', date)::date, 0, 0, 0, amount, liters, 0
  from public.fuel
  union all
  select user_id, date_trunc('month', date)::date, 0, 0, 0, 0, 0, amount
  from public.expenses
  union all
  select user_id, date_trunc('month', date)::date, 0, 0, 0, 0, 0, coalesce(amount, 0)
  from public.maintenance
)
select
  user_id,
  month,
  sum(trips)::int                                   as trips,
  sum(km)                                           as km,
  sum(freight)                                      as freight_total,
  sum(fuel_cost)                                    as fuel_cost,
  sum(liters)                                       as liters,
  sum(expense_cost)                                 as expense_cost,
  sum(freight) - sum(fuel_cost) - sum(expense_cost) as result,
  case when sum(liters) > 0 then round(sum(km) / sum(liters), 2) end as km_per_liter
from ev
group by user_id, month;

revoke all on public.trip_summary, public.monthly_summary from anon;
grant select on public.trip_summary, public.monthly_summary to authenticated;

-- Fim. Confira em: Table Editor (as 5 tabelas devem aparecer com "RLS enabled").
