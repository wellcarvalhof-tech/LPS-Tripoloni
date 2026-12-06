-- 51 — "Escavadeira hidráulica diurna" passa a ser só "Escavadeira hidráulica" (uma obra)
--
-- Renomeia o recurso do histograma na obra escolhida abaixo. O id não muda: equipes,
-- realizado apontado, cenários e linhas de base continuam ligados a ele. O nome antigo vai
-- para os apelidos (aliases), para a importação da planilha de acompanhamento continuar
-- casando sozinha. No painel gerencial ele passa a somar com a "Escavadeira hidráulica" das
-- outras obras e usa o mesmo vínculo com o inventário.
--
-- Se a obra JÁ tiver um recurso "Escavadeira hidráulica", este arquivo não mexe em nada e
-- avisa: aí são dois recursos para juntar num só, e isso é outro passo.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.
--
-- DESFAZER: update public.recursos set nome = '<nome antigo>' where id = '<id mostrado no aviso>';

-- 1) Conferência antes (só lê): as escavadeiras da obra
select o.nome as obra, r.id, r.nome, r.tipo
  from public.recursos r join public.obras o on o.id = r.obra_id
 where o.nome ilike '%palmeira%' and r.nome ilike '%escavadeira%'
 order by o.nome, r.nome;

-- 2) Renomeia
do $$
declare
  _obra  text := '%palmeira%';   -- <<< obra (parte do nome)
  rec    record;
  novo   text;
  n      int := 0;
begin
  for rec in
    select r.id, r.obra_id, r.nome, o.nome as obra
      from public.recursos r join public.obras o on o.id = r.obra_id
     where o.nome ilike _obra
       and r.tipo = 'equipamento'
       and r.nome ~* 'escavadeira\s+hidr.ulica.*diurn[ao]'
  loop
    novo := btrim(regexp_replace(regexp_replace(rec.nome, '[\s\-–(]*diurn[ao]\)?', '', 'i'), '\s+', ' ', 'g'));
    if exists (select 1 from public.recursos x
                where x.obra_id = rec.obra_id and x.id <> rec.id
                  and lower(btrim(x.nome)) = lower(novo)) then
      raise notice 'NADA FEITO em %: já existe um recurso "%" nesta obra — os dois precisam ser juntados.', rec.obra, novo;
      continue;
    end if;
    update public.recursos
       set nome = novo,
           aliases = case when coalesce(aliases,'[]'::jsonb) ? rec.nome then aliases
                          else coalesce(aliases,'[]'::jsonb) || to_jsonb(rec.nome) end
     where id = rec.id;
    n := n + 1;
    raise notice 'Obra %: "%" -> "%" (id %)', rec.obra, rec.nome, novo, rec.id;
  end loop;
  if n = 0 then
    raise notice 'Nenhum recurso renomeado (não achou "escavadeira hidráulica ... diurna" nessa obra, ou já existe a de nome curto).';
  end if;
end $$;

-- 3) Conferência depois
select o.nome as obra, r.id, r.nome, r.aliases
  from public.recursos r join public.obras o on o.id = r.obra_id
 where o.nome ilike '%palmeira%' and r.nome ilike '%escavadeira%'
 order by o.nome, r.nome;
