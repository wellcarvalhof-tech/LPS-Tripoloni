-- 47 — Congela nos cenários e linhas de base o que faltava do histograma
--
-- O histograma de um cenário não sai só da equipe típica de cada serviço. Entram também:
--   * as equipes de macro-grupo, de macrofluxo e as equipes compartilhadas (obras.equipe_macro);
--   * o macro-grupo de cada serviço (servicos.grupo);
--   * o apoio administrativo (apoio_admin: itens e equipes).
-- Até a versão lps-v284 esses três moravam só na obra, e todo cenário lia o valor de HOJE.
-- Mudar a equipe de um grupo, ligar um macro ou trocar o grupo de um serviço redesenhava o
-- histograma de cenários e linhas de base que já estavam prontos.
--
-- A partir da lps-v285 o sistema grava os três dentro do cenário (ajustes_manuais) a cada
-- salvamento. Esta migração faz o mesmo para os cenários que já existem, com o valor que a
-- obra tinha QUANDO o cenário foi salvo pela última vez — reconstruído pela tabela auditoria
-- (migração 23).
--
-- Como acha "o valor naquela data" (T = último salvamento do cenário):
--   1. a última alteração registrada até T → o "depois" dela;
--   2. sem nenhuma até T, a primeira depois de T → o "antes" dela;
--   3. sem nenhuma alteração registrada, o valor de hoje (nunca mudou).
--
-- O macrofluxo da EAP de cada serviço NÃO é recuperado aqui (a EAP não passa pela auditoria):
-- cenário antigo continua usando a EAP de hoje, como já fazia. Ele passa a ficar congelado na
-- próxima vez que o cenário for salvo pelo editor.
--
-- Só mexe em cenário que ainda não tem esses campos. Pode rodar mais de uma vez.
-- Rodar no SQL Editor do Supabase.
--
-- DESFAZER (volta os cenários exatamente como estavam):
--   update public.cenarios c set ajustes_manuais=b.ajustes_manuais
--     from public.bkp_cenarios_47 b where b.id=c.id;

-- Se o editor do Supabase der "Unable to reach the server", é tempo: rode de novo. O script
-- é feito para rodar mais de uma vez, e uma rodada que caiu no meio não grava nada.

set statement_timeout = 0;

-- 0. Cenários que ainda não têm os campos novos --------------------------------------
drop table if exists _alvo47;
create temp table _alvo47 as
select c.id, c.obra_id, c.ajustes_manuais, c.congelado_em, c.created_at
  from public.cenarios c
 where jsonb_typeof(c.ajustes_manuais)='object'
   and (c.ajustes_manuais ? 'ovr' or c.ajustes_manuais ? 'servicos')
   -- sem o campo, ou com ele vazio (null) — que uma rodada anterior desta migração deixou
   and coalesce(jsonb_typeof(c.ajustes_manuais->'equipeMacro'),'') <> 'object';

-- 1. Cópia de segurança -------------------------------------------------------------
create table if not exists public.bkp_cenarios_47 (
  id uuid, obra_id uuid, ajustes_manuais jsonb, copiado_em timestamptz default now());
alter table public.bkp_cenarios_47 enable row level security;
insert into public.bkp_cenarios_47(id, obra_id, ajustes_manuais, copiado_em)
select v.id, v.obra_id, v.ajustes_manuais, now() from _alvo47 v
 where not exists (select 1 from public.bkp_cenarios_47 b where b.id=v.id);

-- 2. Só o pedaço da auditoria que interessa, lido UMA vez ----------------------------
--    (a auditoria inteira é grande; consultar ela item por item é o que estourava o tempo)
--    antes/depois guardam só o campo usado; null = o registro não existia naquele momento.
drop table if exists _aud47;
create temp table _aud47 as
select a.id, a.tabela, a.registro_id, a.obra_id, a.em,
       case when a.antes is null then null
            when a.tabela='obras'    then jsonb_build_object('equipe_macro', a.antes->'equipe_macro')
            when a.tabela='servicos' then jsonb_build_object('grupo', a.antes->'grupo')
            when a.tabela='cenarios' then '{}'::jsonb
            else a.antes end as antes,
       case when a.depois is null then null
            when a.tabela='obras'    then jsonb_build_object('equipe_macro', a.depois->'equipe_macro')
            when a.tabela='servicos' then jsonb_build_object('grupo', a.depois->'grupo')
            when a.tabela='cenarios' then '{}'::jsonb
            else a.depois end as depois,
       (a.tabela='cenarios' and (a.acao='insert'
          or a.antes->'ajustes_manuais' is distinct from a.depois->'ajustes_manuais')) as salvou_cenario
  from public.auditoria a
 where a.obra_id in (select distinct obra_id from _alvo47)
   and a.tabela in ('obras','servicos','apoio_admin','cenarios');
create index on _aud47 (tabela, registro_id, em);
analyze _aud47;

-- 3. Estado de um registro numa data -------------------------------------------------
--    1) última alteração até T → "depois"; 2) senão, primeira depois de T → "antes";
--    3) sem alteração nenhuma → como está hoje (p_hoje; null se não existe mais).
create or replace function pg_temp.estado_em(p_tabela text, p_id uuid, p_t timestamptz, p_hoje jsonb)
returns jsonb language sql stable as $$
  select coalesce(
    (select jsonb_build_array(depois) from _aud47
      where tabela=p_tabela and registro_id=p_id and em<=p_t
      order by em desc, id desc limit 1),
    (select jsonb_build_array(antes) from _aud47
      where tabela=p_tabela and registro_id=p_id and em>p_t
      order by em asc, id asc limit 1),
    jsonb_build_array(p_hoje)
  )->0
$$;

-- 4. Data do último salvamento de cada cenário ---------------------------------------
drop table if exists _cen47;
create temp table _cen47 as
select v.id, v.obra_id,
       coalesce(
         case when coalesce(v.ajustes_manuais->>'salvoEm','') ~ '^\d{4}-\d{2}-\d{2}'
              then (v.ajustes_manuais->>'salvoEm')::timestamptz end,
         (select max(a.em) from _aud47 a
           where a.tabela='cenarios' and a.registro_id=v.id and a.salvou_cenario
             and a.em < coalesce((select min(b.copiado_em) from public.bkp_cenarios_47 b), now())),
         v.congelado_em, v.created_at) as t
  from _alvo47 v;

-- 5. Grava ---------------------------------------------------------------------------
update public.cenarios c set ajustes_manuais =
  c.ajustes_manuais
  -- equipes de macro-grupo / macrofluxo / compartilhadas da obra em T
  -- (obra sem nenhuma equipe de grupo naquela data = {} — nunca null, que faria o cenário ler a obra de hoje)
  || jsonb_build_object('equipeMacro', (
       select case when jsonb_typeof(m.v)='object' then m.v else '{}'::jsonb end
         from (select pg_temp.estado_em('obras', k.obra_id, k.t,
                 (select jsonb_build_object('equipe_macro', o.equipe_macro) from public.obras o where o.id=k.obra_id))
               ->'equipe_macro' as v) m))
  -- itens de apoio administrativo que existiam em T, com a configuração de T
  || jsonb_build_object('apoio', coalesce((
       select jsonb_agg(jsonb_build_object(
                'id', e.st->>'id', 'n1', e.st->>'nivel1', 'n2', e.st->>'nivel2', 'n3', e.st->>'nivel3',
                'cfg', coalesce(e.st->'config','{}'::jsonb))
              order by coalesce((e.st->>'ordem')::int,0), e.st->>'nivel1', e.st->>'nivel3')
         from (
           select pg_temp.estado_em('apoio_admin', ids.id, k.t,
                    (select to_jsonb(x) from public.apoio_admin x where x.id=ids.id)) as st
             from (select x.id from public.apoio_admin x where x.obra_id=k.obra_id
                   union
                   select a.registro_id from _aud47 a
                    where a.tabela='apoio_admin' and a.obra_id=k.obra_id and a.registro_id is not null) ids
         ) e
        where e.st is not null and jsonb_typeof(e.st)='object'), '[]'::jsonb))
  -- macro-grupo de cada serviço do retrato em T
  || case when jsonb_typeof(c.ajustes_manuais->'servicos')='array' then
       jsonb_build_object('servicos', (
         select coalesce(jsonb_agg(
                  case when s.el ? 'grupo'
                         or coalesce(s.el->>'id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                       then s.el
                       else s.el || jsonb_build_object('grupo', coalesce(
                              pg_temp.estado_em('servicos', (s.el->>'id')::uuid, k.t,
                                (select jsonb_build_object('grupo', v.grupo) from public.servicos v
                                  where v.id=(s.el->>'id')::uuid))->>'grupo',''))
                  end order by s.ord), '[]'::jsonb)
           from jsonb_array_elements(c.ajustes_manuais->'servicos') with ordinality s(el, ord)))
     else '{}'::jsonb end
from _cen47 k
where k.id=c.id;

-- 6. Conferência ---------------------------------------------------------------------
select c.nome, k.t as estado_de,
       case when jsonb_typeof(c.ajustes_manuais->'equipeMacro')='object'
            then (select count(*) from jsonb_object_keys(c.ajustes_manuais->'equipeMacro')) end as equipes_de_grupo,
       case when jsonb_typeof(c.ajustes_manuais->'apoio')='array'
            then jsonb_array_length(c.ajustes_manuais->'apoio') end as itens_apoio
  from public.cenarios c join _cen47 k on k.id=c.id
 order by c.obra_id, k.t;
