-- 48 — Obra sem orçamento próprio recebe o orçamento que ficou guardado num cenário
--
-- Com um cenário aberto no editor, "Salvar orçamento" grava no cenário (ajustes_manuais.orcamento),
-- não na obra. Foi assim que obras com orçamento importado e salvo ficaram, para a tela da obra,
-- a AVA e o painel gerencial, sem orçamento nenhum — ele só aparecia com aquele cenário aberto.
-- (A partir da lps-v288 o sistema pergunta, nesse caso, se o orçamento vai também para a obra.)
--
-- O que faz: para cada obra que NÃO tem orçamento próprio e tem orçamento guardado em algum
-- cenário/linha de base, copia esse orçamento para a obra como a versão em uso. Havendo mais de
-- um cenário com orçamento, usa a linha de base ativa; senão, o salvo por último.
-- Obra que já tem orçamento próprio não é tocada. O cenário não é alterado.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez (na segunda não acha mais nada).
--
-- DESFAZER:
--   update public.obras o set orcamento=b.orcamento
--     from public.bkp_obras_orcamento_48 b where b.id=o.id;

create or replace function pg_temp.n_itens(j jsonb) returns int language sql immutable as $$
  select case when jsonb_typeof(j->'itens')='array' then jsonb_array_length(j->'itens') else 0 end
$$;
-- a obra tem orçamento próprio? (formato de versões ou o antigo, com pelo menos um item)
create or replace function pg_temp.tem_orc(j jsonb) returns boolean language sql immutable as $$
  select case
    when j is null or jsonb_typeof(j)<>'object' then false
    when jsonb_typeof(j->'versoes')='array' then
      exists(select 1 from jsonb_array_elements(j->'versoes') v where pg_temp.n_itens(v->'orc')>0)
    else pg_temp.n_itens(j)>0 end
$$;

-- 1. Quem recebe e de qual cenário ---------------------------------------------------
drop table if exists _orc48;
create temp table _orc48 as
select distinct on (o.id)
       o.id as obra_id, o.nome as obra, c.id as cen_id, c.nome as cenario,
       c.ajustes_manuais->'orcamento' as orc,
       (select count(*) from public.cenarios c2
         where c2.obra_id=o.id and pg_temp.n_itens(c2.ajustes_manuais->'orcamento')>0) as cenarios_com_orc,
       (select count(distinct c2.ajustes_manuais->'orcamento'->'itens') from public.cenarios c2
         where c2.obra_id=o.id and pg_temp.n_itens(c2.ajustes_manuais->'orcamento')>0) as orcamentos_diferentes
  from public.obras o
  join public.cenarios c on c.obra_id=o.id
 where not pg_temp.tem_orc(o.orcamento)
   and pg_temp.n_itens(c.ajustes_manuais->'orcamento')>0
 order by o.id,
          (c.tipo='baseline' and c.ativo) desc,
          coalesce(case when coalesce(c.ajustes_manuais->>'salvoEm','') ~ '^\d{4}-\d{2}-\d{2}'
                        then (c.ajustes_manuais->>'salvoEm')::timestamptz end, c.created_at) desc;

-- 2. Cópia de segurança do que a obra tem hoje ---------------------------------------
create table if not exists public.bkp_obras_orcamento_48 (
  id uuid, nome text, orcamento jsonb, copiado_em timestamptz default now());
alter table public.bkp_obras_orcamento_48 enable row level security;
insert into public.bkp_obras_orcamento_48(id, nome, orcamento, copiado_em)
select o.id, o.nome, o.orcamento, now()
  from public.obras o join _orc48 k on k.obra_id=o.id
 where not exists (select 1 from public.bkp_obras_orcamento_48 b where b.id=o.id);

-- 3. Grava como a versão em uso da obra ----------------------------------------------
update public.obras o set orcamento = jsonb_build_object(
    'v', 2,
    'ativo', 'v48'||substr(md5(k.cen_id::text),1,10),
    'versoes', jsonb_build_array(jsonb_build_object(
        'id', 'v48'||substr(md5(k.cen_id::text),1,10),
        'nome', coalesce(nullif(k.orc->'cfg'->>'arquivo',''),'Orçamento')||' (trazido do cenário '||k.cenario||')',
        'cenarioId', '',
        'criadoEm', to_char(now() at time zone 'utc','YYYY-MM-DD"T"HH24:MI:SS"Z"'),
        'orc', k.orc)))
  from _orc48 k
 where k.obra_id=o.id;

-- 4. Conferência ---------------------------------------------------------------------
--    orcamentos_diferentes > 1 = os cenários da obra guardam orçamentos diferentes entre si:
--    confira se o escolhido é o certo (dá para trocar a versão em uso na tela de orçamento).
select k.obra, k.cenario as veio_do_cenario, pg_temp.n_itens(k.orc) as itens,
       k.cenarios_com_orc, k.orcamentos_diferentes
  from _orc48 k
 order by k.obra;
