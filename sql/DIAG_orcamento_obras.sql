-- DIAGNÓSTICO — onde está o orçamento de cada obra e quem mexeu nele
-- Só LÊ: não altera nada. Rodar no SQL Editor do Supabase.

-- Resumo de um orçamento (obras.orcamento): as versões, quantos itens cada uma tem, pacote,
-- se está ligada a um cenário e qual está em uso.
create or replace function pg_temp.resumo_orc(j jsonb) returns text language sql immutable as $$
  select case
    when j is null or jsonb_typeof(j)<>'object' then '(vazio)'
    when jsonb_typeof(j->'versoes')='array' then
      coalesce((select string_agg(
          coalesce(v->>'nome','?')||' — '||
          (case when jsonb_typeof(v->'orc'->'itens')='array' then jsonb_array_length(v->'orc'->'itens') else 0 end)||' itens'||
          (case when coalesce(v->>'pacote','')<>'' then ' · pacote '||(v->>'pacote') else '' end)||
          (case when coalesce(v->>'cenarioId','')<>'' then ' · ligada a cenário' else '' end)||
          (case when v->>'id' = j->>'ativo' then ' · EM USO' else '' end),
          '  |  ' order by x.ord)
        from jsonb_array_elements(j->'versoes') with ordinality x(v,ord)), '(nenhuma versão)')
    when jsonb_typeof(j->'itens')='array' then 'formato antigo — '||jsonb_array_length(j->'itens')||' itens'
    else '(vazio)' end
$$;

-- Uma tabela só (o editor mostra só o resultado da última consulta):
--   linhas "HOJE"      = como o orçamento de cada obra está agora;
--   linhas com data    = cada vez que o orçamento de uma obra mudou nos últimos 10 dias,
--                        com quem mudou e como ficou antes e depois (precisa da migração 23).
select * from (
  select null::timestamp as quando, o.nome as obra, 'HOJE' as o_que, null::text as quem,
         null::text as antes, pg_temp.resumo_orc(o.orcamento) as depois
    from public.obras o
  union all
  select (a.em at time zone 'America/Sao_Paulo'), o.nome, a.acao, a.email,
         pg_temp.resumo_orc(a.antes->'orcamento'), pg_temp.resumo_orc(a.depois->'orcamento')
    from public.auditoria a
    left join public.obras o on o.id = a.registro_id
   where a.tabela = 'obras'
     and a.em > now() - interval '10 days'
     and a.antes->'orcamento' is distinct from a.depois->'orcamento'
) t
order by t.obra, t.quando desc nulls first;
