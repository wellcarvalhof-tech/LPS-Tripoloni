-- 58 — Auditoria 48h, em lotes (substitui a limpeza da sql/57)
--
-- Por quê: na sql/57 a primeira limpeza tentava descartar tudo de uma vez. A auditoria é
-- grande e o SQL Editor do Supabase cortou a conexão por tempo ("Unable to reach the server").
-- Além disso, o filtro lia o conteúdo inteiro de cada linha só para saber se já estava
-- descartada — caro.
--
-- O que muda em relação à 57 (a regra é a mesma: conteúdo 48h, quem/quando 1 ano, trava do
-- backup):
--   - auditoria_limpa(_lote) limpa no máximo _lote registros por chamada (0 = todos, que é o
--     que o agendamento das 03h30 usa — lá não há limite de tempo).
--   - Para saber o que falta limpar, olha só se `antes` está preenchido e o TAMANHO de
--     `depois` (sem abrir o conteúdo).
--   - Este script NÃO limpa nada. Ele só cria/acerta as funções e o agendamento. A limpeza
--     você roda depois, em lotes (ver o fim).
--
-- Pode rodar mesmo que a 57 tenha rodado em parte ou não tenha rodado: cria o que faltar.

-- 1. Registro das execuções do backup diário (a trava lê daqui)
create table if not exists public.backup_execucoes (
  id      bigserial primary key,
  em      timestamptz not null default now(),
  tipo    text not null,
  gravou  integer not null default 0,
  falhas  integer not null default 0
);
alter table public.backup_execucoes enable row level security;

create or replace function public.backup_gerar(_tipo text default 'auto')
returns integer language plpgsql security definer set search_path = public as $$
declare
  o record;
  d jsonb;
  n integer := 0;
  f integer := 0;
begin
  for o in select id, nome from public.obras order by nome loop
    begin
      d := public.backup_dados_obra(o.id);
      if d is not null and public.backup_grava(o.id, o.nome, _tipo, null, d) then n := n + 1; end if;
    exception when others then
      f := f + 1;
      raise warning 'backup da obra % falhou: %', o.nome, sqlerrm;
    end;
  end loop;
  if public.backup_grava(null, '(dados gerais)', _tipo, null, public.backup_dados_gerais()) then n := n + 1; end if;
  perform public.backup_limpa();
  insert into public.backup_execucoes(tipo, gravou, falhas) values (_tipo, n, f);
  delete from public.backup_execucoes where em < now() - interval '60 days';
  return n;
end $$;
revoke all on function public.backup_gerar(text) from public, anon, authenticated;

-- 2. A limpeza, em lotes. A versão sem parâmetro (da 57) sai, para não haver duas.
drop function if exists public.auditoria_limpa();

create or replace function public.auditoria_limpa(_lote integer default 0)
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not (
       exists (select 1 from public.backup_execucoes e
                where e.tipo = 'auto' and e.falhas = 0 and e.em > now() - interval '26 hours')
    or (not exists (select 1 from public.backup_execucoes)
        and exists (select 1 from public.backups b where b.tipo = 'auto' and b.em > now() - interval '26 hours'))
  ) then
    raise warning 'auditoria_limpa: nenhum backup automático bem-sucedido nas últimas 26h — limpeza NÃO feita';
    return -1;
  end if;

  -- pendente = mais de 48h e ainda com conteúdo (antes preenchido ou depois grande)
  update public.auditoria a
     set antes  = null,
         depois = jsonb_strip_nulls(jsonb_build_object(
                    '_descartado', true,
                    'nome', coalesce(a.depois->>'nome', a.antes->>'nome')))
   where a.id in (
           select x.id from public.auditoria x
            where x.em < now() - interval '48 hours'
              and (x.antes is not null or coalesce(pg_column_size(x.depois),0) > 300)
            order by x.id
            limit case when coalesce(_lote,0) > 0 then _lote end);
  get diagnostics n = row_count;

  delete from public.auditoria where em < now() - interval '1 year';
  return n;
end $$;
revoke all on function public.auditoria_limpa(integer) from public, anon, authenticated;

-- 3. Agendamento: 03:30 de Brasília (06:30 UTC), tudo de uma vez (no agendamento não há limite de tempo)
do $$
begin
  if exists (select 1 from cron.job where jobname = 'lps-auditoria-limpa') then
    perform cron.unschedule('lps-auditoria-limpa');
  end if;
  perform cron.schedule('lps-auditoria-limpa', '30 6 * * *', 'select public.auditoria_limpa(0)');
end $$;

-- 4. Conferência (rápida: não abre o conteúdo). Deve mostrar os dois agendamentos.
select (select string_agg(jobname||' '||schedule, ' ; ' order by jobname) from cron.job) as agendamentos,
       (select count(*) from public.auditoria) as registros_total,
       (select count(*) from public.auditoria
         where em < now() - interval '48 hours'
           and (antes is not null or coalesce(pg_column_size(depois),0) > 300)) as falta_limpar;

-- ---------------------------------------------------------------------------------------
-- DEPOIS, a limpeza em lotes. Rode esta linha sozinha, várias vezes, até devolver 0:
--
--     select public.auditoria_limpa(2000);
--
-- Cada vez descarta até 2000 registros e devolve quantos. Se der "Unable to reach the
-- server" de novo, baixe para 500. Se devolver -1, a trava segurou (sem backup nas últimas
-- 26h): rode antes  select public.backup_gerar('auto');
--
-- Quando chegar a 0, fora do expediente, rode sozinho:
--     vacuum full public.auditoria;
-- ---------------------------------------------------------------------------------------
