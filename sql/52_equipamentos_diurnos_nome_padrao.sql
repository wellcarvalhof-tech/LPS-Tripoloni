-- 52 — Equipamentos "diurnos" passam a ter o nome padrão, em TODAS as obras
--
-- "Diurno/diurna" só servia para sinalizar o turno. (Os "noturnos" ficam com o nome: são a
-- máquina do 2º turno e contam — desde a lps-v304 o sistema os mostra com o nome convencional
-- e a marca "2º turno", e o painel soma com o de mesmo nome.) Aqui o recurso perde o termo:
--   "ESCAVADEIRA HIDRÁULICA DIURNA"  ->  "ESCAVADEIRA HIDRÁULICA"
--   "CB - CAMINHÃO BASCULANTE (DIURNO)"  ->  "CB - CAMINHÃO BASCULANTE"
-- Só equipamentos; funções (mão de obra) não são tocadas.
--
-- O id não muda: equipes, realizado apontado, cenários e linhas de base continuam ligados.
-- O nome antigo vai para os apelidos (aliases), para a importação da planilha continuar
-- casando sozinha. Substitui o sql/51 (que fazia só uma obra) — rodar os dois não dá problema.
--
-- Se a obra JÁ tiver um recurso com o nome padrão, aquele diurno NÃO é mexido e aparece no
-- aviso: são dois recursos para juntar num só, e isso é outro passo.
--
-- Guarda os nomes de antes em public.bkp_recursos_nome_52.
-- DESFAZER: update public.recursos r set nome=b.nome, aliases=b.aliases
--             from public.bkp_recursos_nome_52 b where b.id=r.id;
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.

-- 1) Conferência antes (só lê)
select o.nome as obra, r.id, r.nome
  from public.recursos r join public.obras o on o.id = r.obra_id
 where r.tipo = 'equipamento' and r.nome ~* 'diurn[ao]'
 order by o.nome, r.nome;

-- 2) Cópia dos nomes de antes
create table if not exists public.bkp_recursos_nome_52 as
  select id, obra_id, nome, aliases, now() as em from public.recursos where false;
alter table public.bkp_recursos_nome_52 enable row level security;   -- sem política: ninguém lê pela API
insert into public.bkp_recursos_nome_52 (id, obra_id, nome, aliases, em)
  select r.id, r.obra_id, r.nome, r.aliases, now() from public.recursos r
   where r.tipo = 'equipamento' and r.nome ~* 'diurn[ao]'
     and not exists (select 1 from public.bkp_recursos_nome_52 b where b.id = r.id);

-- 3) Renomeia
do $$
declare
  rec  record;
  novo text;
  n    int := 0;
  c    int := 0;
begin
  for rec in
    select r.id, r.obra_id, r.nome, o.nome as obra
      from public.recursos r join public.obras o on o.id = r.obra_id
     where r.tipo = 'equipamento' and r.nome ~* 'diurn[ao]'
     order by o.nome, r.nome
  loop
    novo := btrim(regexp_replace(regexp_replace(rec.nome, '[\s\-–(]*diurn[ao]\)?', '', 'gi'), '\s+', ' ', 'g'));
    if novo = '' then
      raise notice 'PULADO em %: "%" ficaria sem nome.', rec.obra, rec.nome;
      continue;
    end if;
    if exists (select 1 from public.recursos x
                where x.obra_id = rec.obra_id and x.id <> rec.id
                  and lower(btrim(x.nome)) = lower(novo)) then
      c := c + 1;
      raise notice 'NADA FEITO em %: "%" — já existe "%" nesta obra (precisa juntar os dois).', rec.obra, rec.nome, novo;
      continue;
    end if;
    update public.recursos
       set nome = novo,
           aliases = case when coalesce(aliases,'[]'::jsonb) ? rec.nome then aliases
                          else coalesce(aliases,'[]'::jsonb) || to_jsonb(rec.nome) end
     where id = rec.id;
    n := n + 1;
    raise notice '%: "%" -> "%"', rec.obra, rec.nome, novo;
  end loop;
  raise notice 'Renomeados: %. Com conflito (não mexidos): %.', n, c;
end $$;

-- 4) Conferência depois: o que ainda tem "diurno" (só os com conflito deveriam sobrar)
select o.nome as obra, r.id, r.nome
  from public.recursos r join public.obras o on o.id = r.obra_id
 where r.tipo = 'equipamento' and r.nome ~* 'diurn[ao]'
 order by o.nome, r.nome;
