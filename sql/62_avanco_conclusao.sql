-- 62 — Avanço físico: serviço concluído e percentual informado
--
-- Uma linha por lote × serviço, com as marcações feitas em Produção Diária → Avanço:
--   concluido : o serviço terminou naquele lote; conta 100% mesmo com menos quantidade que o cadastro
--   final     : % informado pela obra (p), de onde sai a quantidade final estimada (qf)
--   reaberto  : desfaz a marcação dali em diante
-- Cada marcação tem data (em), autor (por) e hora (ts). Vale a última até a data que se está olhando,
-- e por isso marcar hoje não muda o que a Curva S mostrava nas semanas passadas.
--
-- As marcações são da OBRA e valem para todos os cenários. A quantidade cadastrada não é alterada.
-- Enquanto esta migração não rodar, o avanço continua calculado como antes.
-- O backup das 03h e o botão de backup passam a incluir a tabela sozinhos (leem toda tabela com obra_id).
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez. Depois, recarregue a página do sistema.

create table if not exists public.avanco_lote_servico (
  id          uuid primary key default gen_random_uuid(),
  obra_id     uuid not null references public.obras(id)    on delete cascade,
  lote_id     uuid not null references public.lotes(id)    on delete cascade,
  servico_id  uuid not null references public.servicos(id) on delete cascade,
  eventos     jsonb not null default '[]'::jsonb check (jsonb_typeof(eventos) = 'array'),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (lote_id, servico_id)
);

comment on table public.avanco_lote_servico is
  'Marcações de avanço físico (concluído, % informado, reaberto) por lote e serviço. Valem para todos os cenários.';

create index if not exists avanco_lote_servico_obra_idx on public.avanco_lote_servico(obra_id);

alter table public.avanco_lote_servico enable row level security;

-- As mesmas regras da produção diária: membro lê, editor grava, painel da diretoria só lê.
drop policy if exists avanco_lote_servico_select on public.avanco_lote_servico;
create policy avanco_lote_servico_select on public.avanco_lote_servico for select
  using (public.is_obra_member(obra_id));

drop policy if exists avanco_lote_servico_write on public.avanco_lote_servico;
create policy avanco_lote_servico_write on public.avanco_lote_servico for all
  using (public.is_obra_editor(obra_id)) with check (public.is_obra_editor(obra_id));

drop policy if exists avanco_lote_servico_painel on public.avanco_lote_servico;
create policy avanco_lote_servico_painel on public.avanco_lote_servico for select
  using ((select public.painel_liberado()) and public.painel_obra_ok(obra_id));

drop trigger if exists trg_auditoria on public.avanco_lote_servico;
create trigger trg_auditoria after insert or update or delete on public.avanco_lote_servico
  for each row execute function public.tg_auditoria();

notify pgrst, 'reload schema';

-- Conferência: deve trazer 3 políticas e 1 gatilho
select (select count(*) from pg_policies where schemaname = 'public' and tablename = 'avanco_lote_servico') as politicas,
       (select count(*) from pg_trigger where tgrelid = 'public.avanco_lote_servico'::regclass and not tgisinternal) as gatilhos;
