-- 61 — Observação na programação semanal
--
-- Campo livre em cada linha da semana (Last Planner → Programação Semanal), ao lado da causa.
-- O responsável não precisa de migração: a coluna compromissos.responsavel existe desde a 01.
--
-- Enquanto esta migração não rodar, a tela funciona normalmente e só não mostra a Observação.
-- Depois de rodar, recarregue a página do sistema.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.

alter table public.compromissos add column if not exists observacao text;

notify pgrst, 'reload schema';

-- Conferência: deve trazer as duas colunas
select column_name, data_type
  from information_schema.columns
 where table_schema = 'public' and table_name = 'compromissos'
   and column_name in ('responsavel','observacao');
