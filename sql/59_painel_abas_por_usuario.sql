-- 59 — Painel gerencial: abas escolhidas por usuário
--
-- Até aqui as abas do painel eram iguais para todos (painel_config). Agora cada pessoa em
-- painel_acessos pode ter a própria lista de abas:
--
--   abas = null                  → segue a configuração geral (Acessos → Painel gerencial);
--   abas = ["ind","hist",...]    → vê só estas abas (substitui a configuração geral).
--
-- Chaves: ind (Indicadores), curva (Curva S), hist (Histograma), tc (Tempo-Caminho),
-- prod (Produção), psem (Produtividade), fifi (Físico-Financeiro),
-- orc (Previsão de Faturamento e Margem Operacional).
--
-- Quem gerencia continua sendo só o desenvolvedor (policy painel_acessos_admin, da 49). A
-- pessoa já lê a própria linha (policy painel_acessos_proprio), e é dali que o app tira as
-- abas dela. Como nas outras opções do painel, esconder é na TELA: o banco libera a leitura
-- das obras escolhidas para todos do painel.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.

alter table public.painel_acessos add column if not exists abas jsonb;

alter table public.painel_acessos drop constraint if exists painel_acessos_abas_lista;
alter table public.painel_acessos add constraint painel_acessos_abas_lista
  check (abas is null or jsonb_typeof(abas) = 'array');

-- Conferência
select email, nome, ativo, coalesce(abas::text, '(configuração geral)') as abas
  from public.painel_acessos order by criado_em;
