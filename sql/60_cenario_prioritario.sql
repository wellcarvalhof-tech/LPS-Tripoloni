-- 60 — Cenário prioritário da obra
--
-- Na tela Cenários, a estrela (★) marca o cenário que a obra mostra sempre que alguém abre o
-- sistema. Ele entra no mesmo modo do botão "Ver": matriz, curvas, histograma, relatórios e o
-- Resumo do planejamento mostram o cenário, com a faixa de aviso e o "Sair" para voltar à
-- referência. A obra não é alterada.
--
--   prioritario = false (padrão) → a obra abre na referência (linha de base ativa ou ao vivo);
--   prioritario = true           → a obra abre mostrando este cenário.
--
-- No máximo um por obra (índice único parcial). Quem já pode editar os cenários da obra pode
-- marcar e desmarcar: as policies de cenarios não mudam.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.

alter table public.cenarios add column if not exists prioritario boolean not null default false;

create unique index if not exists cenarios_um_prioritario_por_obra
  on public.cenarios (obra_id) where prioritario;

-- Conferência
select o.nome as obra, c.nome as cenario, c.tipo, c.revisao
  from public.cenarios c join public.obras o on o.id = c.obra_id
 where c.prioritario
 order by o.nome;
