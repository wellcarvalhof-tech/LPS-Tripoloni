-- DIAG — Quanto espaço o banco está usando (plano Free do Supabase: limite de 500 MB de banco)
-- Rodar no SQL Editor do Supabase. Só lê, não muda nada.

-- 1) Tamanho total do banco
select 'banco inteiro' as o_que, pg_size_pretty(pg_database_size(current_database())) as tamanho;

-- 2) As 15 maiores tabelas (com índices e o TOAST, onde fica o jsonb grande)
select c.relname as tabela,
       pg_size_pretty(pg_total_relation_size(c.oid)) as tamanho,
       c.reltuples::bigint as linhas_aprox
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind = 'r'
 order by pg_total_relation_size(c.oid) desc
 limit 15;

-- 3) Os backups automáticos (sql/53): quantos e quanto ocupam, por obra
select coalesce(obra_nome,'(dados gerais)') as obra, count(*) as backups,
       pg_size_pretty(sum(pg_column_size(dados))::bigint) as espaco,
       min(em) as mais_antigo, max(em) as mais_novo
  from public.backups
 group by 1 order by sum(pg_column_size(dados)) desc;
