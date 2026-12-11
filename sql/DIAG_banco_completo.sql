-- DIAG — Raio-x do banco inteiro: o que ocupa espaço e o que o app não usa
--
-- SÓ LÊ. Não apaga, não altera, não cria nada que fique no banco.
-- Rodar no SQL Editor do Supabase (cole tudo e clique Run). Sai UMA tabela só, com as colunas:
--   ordem · secao · item · detalhe · tamanho · linhas
-- O editor mostra só o resultado da última consulta, por isso está tudo numa consulta.
-- Pode levar até um minuto (a seção 14 abre 300 registros da auditoria).
-- Para mandar ao desenvolvedor: botão de exportar CSV do resultado, ou prints rolando a tabela.
--
-- Seções:
--   01 Banco inteiro            08 Orçamento de cada obra (versões e resumos REPLAN)
--   02 Por schema               09 Cenários: os 25 maiores
--   03 25 maiores (todos)       10 Cenários por obra
--   04 Tabelas do app + uso     11 Peso de cada obra somando todas as tabelas
--   05 Auditoria por tabela     12 Linhas órfãs (de obra que não existe mais)
--   06 Auditoria por mês        13 Índices nunca usados
--   07 Backups por obra         14 Auditoria: quanto é repetição (amostra das 300 últimas)
--   07b Colunas grandes de cada obra

with
-- tabelas do schema public
t as (
  select c.oid, c.relname::text as tabela,
         pg_total_relation_size(c.oid) as total, pg_relation_size(c.oid) as dados,
         pg_indexes_size(c.oid) as indices,
         coalesce(s.n_live_tup,0) as vivas, coalesce(s.n_dead_tup,0) as mortas
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    left join pg_stat_user_tables s on s.relid=c.oid
   where n.nspname='public' and c.relkind='r'
),
-- o que o app (index.html) faz com cada tabela — levantado no código em dez/2026
uso(tabela,uso) as (values
  ('obras','usada'),('lotes','usada'),('servicos','usada'),('lote_servico','usada'),('cenarios','usada'),
  ('recursos','usada'),('apontamento_recursos','usada'),('apoio_admin','usada'),('producao_diaria','usada'),
  ('rdo_dia','usada'),('presenca','usada'),('planos_semanais','usada'),('compromissos','usada'),
  ('restricoes','usada'),('causas_nao_cumprimento','usada'),('lote_estacas','usada'),('estaca_quantidades','usada'),
  ('estaca_apontamentos','usada'),('obra_membros','usada'),('obra_convites','usada'),('user_roles','usada'),
  ('painel_acessos','usada'),('painel_config','usada'),('inventario_equipamentos','usada'),('sugestoes','usada'),
  ('edicao_travas','usada (pelas funções de trava)'),
  ('auditoria','histórico de alterações (cópias)'),('backups','cópias de segurança automáticas'),
  ('atividades','NÃO usada pelo app (esquema antigo)'),('equipes','NÃO usada pelo app (esquema antigo)'),
  ('medicoes','NÃO usada pelo app (esquema antigo)'),('servico_precedencias','NÃO usada pelo app (esquema antigo)'),
  ('apoio_alocacao','NÃO usada pelo app (esquema antigo)')
),
-- tabelas com obra_id: linhas e bytes por obra (consulta montada por tabela, via query_to_xml).
-- O tamanho é a soma de pg_column_size coluna a coluna: mede o que está gravado (comprimido)
-- sem descompactar nada — medir a linha inteira descompactaria a auditoria toda.
porobra as (
  select ic.table_name::text as tabela, x.obra, x.n, x.tam
    from information_schema.columns ic
    cross join lateral (select string_agg(format('coalesce(pg_column_size(x.%I),0)', c2.column_name::text), '+') as soma
                          from information_schema.columns c2
                         where c2.table_schema='public' and c2.table_name=ic.table_name) cs
    cross join lateral xmltable('/table/row'
      passing query_to_xml(format(
        'select obra_id::text as obra, count(*) as n, sum(%s)::bigint as tam from public.%I x group by 1',
        cs.soma, ic.table_name::text), false, false, '')
      columns obra text path 'obra', n bigint path 'n', tam bigint path 'tam') x
   where ic.table_schema='public' and ic.column_name='obra_id'
     and ic.table_name::text not like 'bkp\_%' and ic.table_name::text in (select tabela from t)
),
obra_nome as (select id::text as id, nome::text as nome from public.obras),
-- auditoria: amostra das 300 últimas alterações de obra/cenário, para medir o que é repetição
-- (campo que não mudou, gravado igual no "antes" e no "depois")
aud_am as (
  select a.id, a.tabela, pg_column_size(a.antes)+pg_column_size(a.depois) as tam,
         (select coalesce(sum(pg_column_size(a.antes->k)),0)*2 from jsonb_object_keys(a.antes) k
           where a.depois ? k and a.antes->k = a.depois->k) as repetido
    from public.auditoria a
   where a.acao='update' and a.tabela in ('obras','cenarios')
     and jsonb_typeof(a.antes)='object' and jsonb_typeof(a.depois)='object'
   order by a.id desc limit 300
),
linhas as (
  -- 01
  select 1 as ordem, 'Banco inteiro'::text as secao, current_database()::text as item, 'limite do plano Free: 500 MB'::text as detalhe,
         pg_database_size(current_database())::bigint as bytes, null::bigint as linhas
  -- 02
  union all
  select 2, 'Por schema', n.nspname::text,
         case n.nspname when 'public' then 'dados do app' when 'auth' then 'usuários e sessões (Supabase)'
           when 'storage' then 'arquivos (Supabase)' when 'cron' then 'agendamentos (pg_cron) e o histórico deles'
           when 'net' then 'chamadas HTTP (pg_net)' when 'realtime' then 'tempo real (Supabase)' else '' end,
         sum(pg_total_relation_size(c.oid))::bigint, null
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where c.relkind in ('r','m') and n.nspname not in ('pg_catalog','information_schema') and n.nspname not like 'pg_toast%'
   group by n.nspname
  -- 03
  union all
  select * from (
    select 3, '25 maiores (todos os schemas)', (n.nspname||'.'||c.relname)::text, ''::text,
           pg_total_relation_size(c.oid)::bigint, c.reltuples::bigint
      from pg_class c join pg_namespace n on n.oid=c.relnamespace
     where c.relkind in ('r','m') and n.nspname not in ('pg_catalog','information_schema')
     order by pg_total_relation_size(c.oid) desc limit 25) z3
  -- 04
  union all
  select 4, 'Tabelas do app', t.tabela,
         coalesce(u.uso, case when t.tabela like 'bkp\_%' then 'cópia feita por uma migração (sql/46, 47, 48, 52) — só serve para desfazer aquela migração'
                              else 'não reconhecida' end)
         ||' · dados '||pg_size_pretty(t.dados)||' · índices '||pg_size_pretty(t.indices)
         ||case when t.mortas>0 then ' · linhas mortas (espaço não devolvido): '||t.mortas else '' end,
         t.total, t.vivas
    from t left join uso u on u.tabela=t.tabela
  -- 05
  union all
  select 5, 'Auditoria por tabela', a.tabela, 'alterações registradas',
         sum(coalesce(pg_column_size(a.antes),0)+coalesce(pg_column_size(a.depois),0))::bigint, count(*)
    from public.auditoria a group by a.tabela
  -- 06
  union all
  select 6, 'Auditoria por mês', to_char(date_trunc('month',a.em),'YYYY-MM'), '',
         sum(coalesce(pg_column_size(a.antes),0)+coalesce(pg_column_size(a.depois),0))::bigint, count(*)
    from public.auditoria a group by date_trunc('month',a.em)
  -- 07
  union all
  select 7, 'Backups por obra', coalesce(x.obra,'(dados gerais)'), 'de '||coalesce(x.de,'')||' a '||coalesce(x.ate,''), x.tam, x.n
    from xmltable('/table/row' passing (case when to_regclass('public.backups') is not null then
           query_to_xml('select obra_nome as obra, count(*) as n, sum(pg_column_size(dados))::bigint as tam,
                                min(em)::date::text as de, max(em)::date::text as ate from public.backups group by 1', false, false, '')
           else '<table/>'::xml end)
      columns obra text path 'obra', n bigint path 'n', tam bigint path 'tam', de text path 'de', ate text path 'ate') x
  -- 07b
  union all
  select * from (
    select 7.5, 'Colunas grandes de cada obra', o.nome::text, e.key::text||' (descompactado)', pg_column_size(e.value)::bigint, null::bigint
      from public.obras o cross join lateral jsonb_each(to_jsonb(o)) e
     where pg_column_size(e.value) > 20000
     order by pg_column_size(e.value) desc limit 60) z7
  -- 08
  union all
  select 8, 'Orçamento de cada obra', o.nome::text,
         'versões do orçamento: '||coalesce(jsonb_array_length(case when jsonb_typeof(o.orcamento->'versoes')='array' then o.orcamento->'versoes' end),0)
         ||' ('||pg_size_pretty(coalesce(pg_column_size(o.orcamento->'versoes'),0)::bigint)||')'
         ||' · resumos REPLAN importados: '||coalesce(jsonb_array_length(case when jsonb_typeof(o.orcamento->'resumos')='array' then o.orcamento->'resumos' end),0)
         ||' ('||pg_size_pretty(coalesce(pg_column_size(o.orcamento->'resumos'),0)::bigint)||')',
         coalesce(pg_column_size(o.orcamento),0)::bigint, null
    from public.obras o where o.orcamento is not null
  -- 09
  union all
  select * from (
    select 9, 'Cenários: os 25 maiores', (o.nome||' · '||c.nome)::text,
           coalesce(c.tipo,'')||case when c.ativo then ' · ATIVO' else '' end
           ||case when c.ajustes_manuais ? 'orcamento' then ' · guarda cópia do orçamento' else '' end,
           coalesce(pg_column_size(c.ajustes_manuais),0)::bigint, null::bigint
      from public.cenarios c left join public.obras o on o.id=c.obra_id
     order by coalesce(pg_column_size(c.ajustes_manuais),0) desc limit 25) z9
  -- 10
  union all
  select 10, 'Cenários por obra', coalesce(o.nome,'(obra apagada)')::text,
         count(*) filter (where c.tipo='baseline')||' linha(s) de base · '||count(*) filter (where coalesce(c.tipo,'rascunho')<>'baseline')||' rascunho(s)',
         sum(coalesce(pg_column_size(c.ajustes_manuais),0))::bigint, count(*)
    from public.cenarios c left join public.obras o on o.id=c.obra_id
   group by o.nome
  -- 11
  union all
  select 11, 'Peso de cada obra (todas as tabelas)', w.quem,
         string_agg(w.tabela||' '||w.n, ', ' order by w.tam desc),
         sum(w.tam)::bigint, sum(w.n)::bigint
    from (select p.*, coalesce(nm.nome, case when p.obra is null then '(sem obra: dados gerais)' else '(obra apagada) '||p.obra end) as quem
            from porobra p left join obra_nome nm on nm.id=p.obra) w
   group by w.quem
  -- 12
  union all
  select 12, 'Linhas órfãs (obra que não existe mais)', p.tabela, 'obra_id '||p.obra, p.tam, p.n
    from porobra p where p.obra is not null and not exists (select 1 from obra_nome nm where nm.id=p.obra)
  -- 13
  union all
  select 13, 'Índices nunca usados', (s.relname||' · '||s.indexrelname)::text, 'idx_scan = 0 desde a última estatística',
         pg_relation_size(s.indexrelid)::bigint, null
    from pg_stat_user_indexes s join pg_index i on i.indexrelid=s.indexrelid
   where s.schemaname='public' and s.idx_scan=0 and not i.indisunique and not i.indisprimary
  -- 14
  union all
  select 14, 'Auditoria: repetição (amostra)', tabela,
         count(*)||' alterações · '||round(100.0*sum(repetido)/nullif(sum(tam),0),1)||'% é campo que não mudou (gravado igual antes e depois)',
         sum(tam)::bigint, count(*)
    from aud_am group by tabela
)
select ordem, secao, item, detalhe, pg_size_pretty(bytes) as tamanho, linhas
  from linhas
 order by ordem, bytes desc nulls last, item;
