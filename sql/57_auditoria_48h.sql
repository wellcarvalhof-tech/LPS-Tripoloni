-- !!! NÃO RODE ESTE. Use a sql/58_auditoria_limpa_em_lotes.sql: a limpeza de uma vez daqui
-- !!! estoura o tempo do SQL Editor ("Unable to reach the server"). A 58 faz o mesmo em lotes.
--
-- 57 — Auditoria enxuta: conteúdo por 48h, quem/quando por 1 ano
--
-- Decisão (11/12/2026): o banco passou do limite do plano Free e o grosso é a auditoria, que
-- guarda a linha inteira (antes e depois) a cada gravação — obra com orçamento, cronograma e
-- cenários inteiros. Com o backup automático diário (03h, 7 dias), o detalhe antigo da
-- auditoria vira redundante.
--
-- Regra nova:
--   - O conteúdo (colunas `antes` e `depois`) fica 48 HORAS. Depois disso é descartado: fica
--     só o nome do registro e a marca "_descartado". É esse conteúdo que permite o
--     "↺ voltar ao estado anterior" — depois de 48h, volta-se pelo backup do dia.
--   - Quem alterou, quando, em que tabela e qual registro ficam 1 ANO (texto curto).
--   - TRAVA: a limpeza só roda se o backup automático rodou nas últimas 26 horas. Se o backup
--     falhar, a auditoria continua guardando tudo até ele voltar.
--   - A limpeza roda todo dia às 03:30 de Brasília, logo depois do backup das 03:00.
--
-- Para a trava, o backup diário passa a registrar cada execução na tabela backup_execucoes
-- (o histórico de execuções do pg_cron não está sendo gravado neste projeto).
--
-- ATENÇÃO: a primeira limpeza, no fim deste script, descarta DE VEZ o conteúdo de todas as
-- alterações com mais de 48h. Não tem volta. Os dados das obras NÃO são mexidos.
--
-- Rodar no SQL Editor do Supabase. Depois, FORA DO EXPEDIENTE, rode SOZINHO numa consulta
-- separada (trava as gravações do app enquanto roda, de segundos a poucos minutos):
--     vacuum full public.auditoria;
-- Sem ele o espaço descartado não volta para o limite de 500 MB.

-- Tamanho antes
select 'antes' as quando, pg_size_pretty(pg_database_size(current_database())) as banco,
       pg_size_pretty(pg_total_relation_size('public.auditoria')) as tabela_auditoria,
       (select count(*) from public.auditoria) as registros;

-- 1. Registro das execuções do backup diário (a trava lê daqui) ---------------------------
create table if not exists public.backup_execucoes (
  id      bigserial primary key,
  em      timestamptz not null default now(),
  tipo    text not null,
  gravou  integer not null default 0,   -- obras com backup novo (só grava quando a obra mudou)
  falhas  integer not null default 0    -- obras em que o backup deu erro
);
alter table public.backup_execucoes enable row level security;   -- sem policy: só as funções leem

-- O backup diário: igual ao da sql/55, contando as falhas e registrando a execução.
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

-- 2. A limpeza da auditoria ---------------------------------------------------------------
-- Devolve quantos registros perderam o conteúdo, ou -1 quando a trava segurou (sem backup
-- recente). Na primeira vez ainda não há registro em backup_execucoes: vale então o último
-- backup automático gravado na tabela backups.
create or replace function public.auditoria_limpa()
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

  -- conteúdo com mais de 48h: fica só o nome do registro e a marca de descartado
  update public.auditoria a
     set antes  = null,
         depois = jsonb_strip_nulls(jsonb_build_object(
                    '_descartado', true,
                    'nome',  coalesce(a.depois->>'nome',  a.antes->>'nome'),
                    'email', coalesce(a.depois->>'email', a.antes->>'email')))
   where a.em < now() - interval '48 hours'
     and not coalesce((a.depois->>'_descartado')::boolean, false);
  get diagnostics n = row_count;

  -- quem/quando: 1 ano
  delete from public.auditoria where em < now() - interval '1 year';
  return n;
end $$;
revoke all on function public.auditoria_limpa() from public, anon, authenticated;

-- 3. Agendamento: todo dia às 06:30 UTC = 03:30 de Brasília (depois do backup das 03:00) ----
do $$
begin
  if exists (select 1 from cron.job where jobname = 'lps-auditoria-limpa') then
    perform cron.unschedule('lps-auditoria-limpa');
  end if;
  perform cron.schedule('lps-auditoria-limpa', '30 6 * * *', 'select public.auditoria_limpa()');
end $$;

-- 4. Primeira limpeza, agora (-1 = a trava segurou: não havia backup nas últimas 26h; aí
--    rode select public.backup_gerar('auto'); e depois select public.auditoria_limpa();)
select public.auditoria_limpa() as registros_descartados;

-- Conferência (é o resultado que o SQL Editor mostra). O tamanho só cai depois do vacuum full
-- (ver o topo); aqui o que conta são as colunas de registros.
select (select count(*) from public.auditoria) as registros_total,
       (select count(*) from public.auditoria where coalesce((depois->>'_descartado')::boolean,false)) as so_quem_quando,
       (select count(*) from public.auditoria where not coalesce((depois->>'_descartado')::boolean,false)) as com_conteudo_ultimas_48h,
       (select min(em) at time zone 'America/Sao_Paulo' from public.auditoria where not coalesce((depois->>'_descartado')::boolean,false)) as conteudo_desde,
       (select string_agg(jobname||' '||schedule, ' ; ' order by jobname) from cron.job) as agendamentos,
       pg_size_pretty(pg_total_relation_size('public.auditoria')) as tabela_auditoria_antes_do_vacuum;
