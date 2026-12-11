-- ============================================================
-- Restaurar um cenário (ou o cronograma da obra) para um estado anterior.
--
-- Duas fontes:
--   A) a AUDITORIA (migração 23) — o antes/depois de CADA gravação, com hora e quem gravou.
--      Desde a sql/57 o antes/depois fica só 48 HORAS (depois, só quem e quando);
--   B) os BACKUPS (migração 53/55/56) — o retrato da obra inteira 1 vez por dia, às 03h, por 7 dias.
--      Para mais longe que isso: o arquivo .json baixado pelo botão 🛡 Backup.
--
-- Use quando o "↺ voltar ao estado anterior" do Histórico de alterações não der certo.
-- Rode no SQL Editor do Supabase, UM PASSO POR VEZ. Os passos 1 e 2 só consultam.
-- Antes de restaurar, ninguém pode estar com o cenário aberto no app — senão o salvamento
-- dele grava por cima de novo. Peça para a equipe sair do cenário (ou fechar o app).
-- ============================================================


-- ------------------------------------------------------------
-- A1 — gravações de cenários de uma obra num dia (só leitura)
--     Roda do jeito que está: mostra as de HOJE, de todas as obras.
--     Para uma obra só, ponha parte do nome entre os % (ex.: '%Maring%').
--     Para outro dia, troque a linha da data por: = date '2026-12-05'
-- ------------------------------------------------------------
select
  a.id                                            as auditoria_id,
  a.em at time zone 'America/Sao_Paulo'           as quando_brasilia,
  a.email                                         as quem,
  a.registro_id                                   as cenario_id,
  o.nome                                          as obra,
  coalesce(a.depois->>'nome', a.antes->>'nome')   as cenario,
  a.antes->'ajustes_manuais'->>'salvoEm'          as antes_salvo_em,
  a.depois->'ajustes_manuais'->>'salvoEm'         as depois_salvo_em,
  length(a.antes::text)                           as tam_antes,
  length(a.depois::text)                          as tam_depois
from public.auditoria a
join public.obras o on o.id = a.obra_id
where a.tabela = 'cenarios'
  and o.nome ilike '%%'
  and (a.em at time zone 'America/Sao_Paulo')::date = (now() at time zone 'America/Sao_Paulo')::date
order by a.em;


-- ------------------------------------------------------------
-- A2 — restaurar o cenário a partir de UMA linha da auditoria
--     <AUDITORIA_ID> = o auditoria_id do passo A1.
--     Escolha UMA das duas:
--       'antes'  = como estava ANTES daquela gravação (desfaz a gravação)
--       'depois' = como ficou DEPOIS daquela gravação (volta para aquele momento)
-- ------------------------------------------------------------
-- update public.cenarios c
--    set ajustes_manuais = a.antes->'ajustes_manuais'          -- ou a.depois->'ajustes_manuais'
--   from public.auditoria a
--  where a.id = <AUDITORIA_ID>
--    and a.tabela = 'cenarios'
--    and c.id = a.registro_id
-- returning c.id, c.nome, c.ajustes_manuais->>'salvoEm' as salvo_em_restaurado;


-- ------------------------------------------------------------
-- A3 — o mesmo para o cronograma DA OBRA (tabela obras, ajustes_manuais)
-- ------------------------------------------------------------
-- select a.id, a.em at time zone 'America/Sao_Paulo' as quando, a.email
--   from public.auditoria a join public.obras o on o.id = a.obra_id
--  where a.tabela = 'obras' and o.nome ilike '%NOME DA OBRA%'
--  order by a.em desc limit 30;
--
-- update public.obras o
--    set ajustes_manuais = a.antes->'ajustes_manuais'          -- ou a.depois->'ajustes_manuais'
--   from public.auditoria a
--  where a.id = <AUDITORIA_ID> and a.tabela = 'obras' and o.id = a.registro_id
-- returning o.id, o.nome;


-- ------------------------------------------------------------
-- B1 — backups de uma obra (só leitura; precisa da migração 53)
-- ------------------------------------------------------------
-- select b.id as backup_id, b.em at time zone 'America/Sao_Paulo' as quando, b.tipo, b.email,
--        pg_size_pretty(b.tamanho::bigint) as tamanho
--   from public.backups b
--  where b.obra_nome ilike '%NOME DA OBRA%'
--  order by b.em desc;


-- ------------------------------------------------------------
-- B2 — os cenários dentro de um backup (só leitura)
-- ------------------------------------------------------------
-- select c->>'id' as cenario_id, c->>'nome' as cenario, c->'ajustes_manuais'->>'salvoEm' as salvo_em
--   from public.backups b, jsonb_array_elements(b.dados->'tabelas'->'cenarios') c
--  where b.id = <BACKUP_ID>;


-- ------------------------------------------------------------
-- B3 — restaurar um cenário do backup
-- ------------------------------------------------------------
-- update public.cenarios x
--    set ajustes_manuais = c->'ajustes_manuais'
--   from public.backups b, jsonb_array_elements(b.dados->'tabelas'->'cenarios') c
--  where b.id = <BACKUP_ID>
--    and c->>'id' = '<CENARIO_ID>'
--    and x.id = (c->>'id')::uuid
-- returning x.id, x.nome;


-- ------------------------------------------------------------
-- B4 — restaurar o cronograma da obra do backup
-- ------------------------------------------------------------
-- update public.obras o
--    set ajustes_manuais = b.dados->'obra'->'ajustes_manuais'
--   from public.backups b
--  where b.id = <BACKUP_ID> and o.id = b.obra_id
-- returning o.id, o.nome;
