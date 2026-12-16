-- ELA | Propostas com validade de 90 dias
-- Executar uma única vez no Supabase > SQL Editor.

create table if not exists public.ela_propostas (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  telefone text,
  email text,
  nif text,
  itens jsonb not null default '[]'::jsonb,
  preco_total numeric not null default 0,
  preco_final numeric not null default 0,
  cupao_codigo text,
  desconto_percentagem integer,
  status text not null default 'pendente'
    check (status in ('pendente', 'convertida')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '90 days'),
  converted_at timestamptz,
  pedido_id uuid references public.pedidos(id) on delete set null
);

create index if not exists ela_propostas_status_expira_idx
  on public.ela_propostas (status, expires_at);
create index if not exists ela_propostas_nome_idx
  on public.ela_propostas (lower(nome));

-- A aplicação atual usa a chave anon do Supabase e autenticação própria no site.
-- Esta política mantém o mesmo modelo de acesso do frontend existente.
alter table public.ela_propostas enable row level security;
drop policy if exists "ELA propostas acesso frontend" on public.ela_propostas;
create policy "ELA propostas acesso frontend"
  on public.ela_propostas
  for all
  to anon, authenticated
  using (true)
  with check (true);

grant select, insert, update, delete on public.ela_propostas to anon, authenticated;

-- Limpeza automática diária: apaga apenas propostas ainda pendentes com 90+ dias.
-- Propostas convertidas em pedidos nunca são eliminadas por esta rotina.
create or replace function public.ela_apagar_propostas_expiradas()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  apagadas integer;
begin
  delete from public.ela_propostas
  where status = 'pendente'
    and expires_at <= now();
  get diagnostics apagadas = row_count;
  return apagadas;
end;
$$;

-- Ativa o agendamento diário às 03:15 (hora UTC).
create extension if not exists pg_cron with schema extensions;

do $$
declare
  job_id bigint;
begin
  select jobid into job_id
  from cron.job
  where jobname = 'ela-limpar-propostas-expiradas';

  if job_id is not null then
    perform cron.unschedule(job_id);
  end if;

  perform cron.schedule(
    'ela-limpar-propostas-expiradas',
    '15 3 * * *',
    $job$select public.ela_apagar_propostas_expiradas();$job$
  );
end;
$$;

-- Teste de configuração: deve devolver a data/hora do servidor e o nome do job.
select jobname, schedule, active
from cron.job
where jobname = 'ela-limpar-propostas-expiradas';
