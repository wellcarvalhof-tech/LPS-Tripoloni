-- DIAGNÓSTICO — orçamento guardado DENTRO de cenários e linhas de base
-- Só LÊ: não altera nada. Rodar no SQL Editor do Supabase.
--
-- Com um cenário aberto no editor, "Salvar orçamento" grava no cenário (ajustes_manuais.orcamento),
-- não na obra. Esta consulta mostra, numa tabela só:
--   linhas "HOJE"   = cada cenário/linha de base que tem orçamento guardado agora;
--   linhas com data = cada vez que o orçamento guardado num cenário mudou nos últimos 10 dias,
--                     inclusive cenário apagado (o_que = delete) — precisa da migração 23.

create or replace function pg_temp.n_itens(j jsonb) returns int language sql immutable as $$
  select case when jsonb_typeof(j->'itens')='array' then jsonb_array_length(j->'itens') else 0 end
$$;

select * from (
  select null::timestamp as quando, o.nome as obra, c.nome as cenario,
         c.tipo || coalesce(' '||c.revisao,'') || (case when c.ativo then ' (ativa)' else '' end) as tipo,
         'HOJE' as o_que, null::text as quem,
         null::int as itens_antes, pg_temp.n_itens(c.ajustes_manuais->'orcamento') as itens_depois
    from public.cenarios c
    join public.obras o on o.id = c.obra_id
   where pg_temp.n_itens(c.ajustes_manuais->'orcamento') > 0
  union all
  select (a.em at time zone 'America/Sao_Paulo'), o.nome,
         coalesce(a.depois->>'nome', a.antes->>'nome'),
         coalesce(a.depois->>'tipo', a.antes->>'tipo'),
         a.acao, a.email,
         pg_temp.n_itens(a.antes->'ajustes_manuais'->'orcamento'),
         pg_temp.n_itens(a.depois->'ajustes_manuais'->'orcamento')
    from public.auditoria a
    left join public.obras o on o.id = a.obra_id
   where a.tabela = 'cenarios'
     and a.em > now() - interval '10 days'
     and pg_temp.n_itens(a.antes->'ajustes_manuais'->'orcamento') <> pg_temp.n_itens(a.depois->'ajustes_manuais'->'orcamento')
) t
order by t.obra, t.quando desc nulls first;
