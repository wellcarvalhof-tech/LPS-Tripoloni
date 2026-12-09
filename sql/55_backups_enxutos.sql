-- 55 — Backups automáticos mais enxutos (o banco passou do limite do plano Free: 500 MB)
--
-- Por quê: a migração 53 gera um retrato completo de cada obra 4 vezes por dia (sempre que
-- a obra mudou) e guarda 30 dias. Com as obras sendo editadas todo dia, isso enche o banco.
--
-- O que muda:
--   - O backup automático passa a rodar 1 vez por dia, às 03:00 de Brasília.
--   - Guarda 7 dias de backups automáticos, e só o último de cada dia por obra.
--   - Os manuais (botão 🛡 Backup) ficam 30 dias (eram 90).
--   - O último backup de cada obra continua nunca sendo apagado.
--   - Faz a limpeza agora mesmo.
--
-- ATENÇÃO: apaga de vez os backups que saem da regra acima (os mais velhos que 7 dias e os
-- intermediários de cada dia). Os dados das obras NÃO são mexidos — só cópias de segurança.
--
-- Rodar no SQL Editor do Supabase. Depois rode SOZINHO, numa consulta separada:
--     vacuum full public.backups;
-- (sem ele o espaço apagado não volta para o limite de 500 MB).

-- Tamanho antes
select 'antes' as quando, pg_size_pretty(pg_database_size(current_database())) as banco,
       pg_size_pretty(pg_total_relation_size('public.backups')) as tabela_backups,
       (select count(*) from public.backups) as backups;

-- A regra de limpeza num lugar só (o backup diário chama e dá para chamar à mão).
create or replace function public.backup_limpa()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  delete from public.backups b
   where b.id not in (select distinct on (x.obra_id) x.id from public.backups x order by x.obra_id, x.em desc)  -- o último de cada obra fica
     and (
          (b.tipo = 'auto' and b.em < now() - interval '7 days')
       or (b.tipo <> 'auto' and b.em < now() - interval '30 days')
       or (b.tipo = 'auto' and b.id not in (   -- dentro dos 7 dias: só o último de cada obra em cada dia
             select distinct on (y.obra_id, (y.em at time zone 'America/Sao_Paulo')::date) y.id
               from public.backups y where y.tipo = 'auto'
              order by y.obra_id, (y.em at time zone 'America/Sao_Paulo')::date, y.em desc))
     );
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.backup_limpa() from public, anon, authenticated;

-- O backup agendado: igual ao da 53, com a limpeza nova.
create or replace function public.backup_gerar(_tipo text default 'auto')
returns integer language plpgsql security definer set search_path = public as $$
declare
  o record;
  d jsonb;
  n integer := 0;
begin
  for o in select id, nome from public.obras order by nome loop
    begin
      d := public.backup_dados_obra(o.id);
      if d is not null and public.backup_grava(o.id, o.nome, _tipo, null, d) then n := n + 1; end if;
    exception when others then
      raise warning 'backup da obra % falhou: %', o.nome, sqlerrm;
    end;
  end loop;
  if public.backup_grava(null, '(dados gerais)', _tipo, null, public.backup_dados_gerais()) then n := n + 1; end if;
  perform public.backup_limpa();
  return n;
end $$;
revoke all on function public.backup_gerar(text) from public, anon, authenticated;

-- Agendamento: 1 vez por dia, 06 UTC = 03:00 em Brasília.
do $$
begin
  if exists (select 1 from cron.job where jobname = 'lps-backup-6h') then
    perform cron.unschedule('lps-backup-6h');
  end if;
  if exists (select 1 from cron.job where jobname = 'lps-backup-diario') then
    perform cron.unschedule('lps-backup-diario');
  end if;
  perform cron.schedule('lps-backup-diario', '0 6 * * *', 'select public.backup_gerar(''auto'')');
end $$;

-- Limpeza agora
select public.backup_limpa() as backups_apagados;

-- Depois (as linhas já foram apagadas; o espaço só volta depois do vacuum full)
select 'depois' as quando, pg_size_pretty(pg_database_size(current_database())) as banco,
       pg_size_pretty(pg_total_relation_size('public.backups')) as tabela_backups,
       (select count(*) from public.backups) as backups;
