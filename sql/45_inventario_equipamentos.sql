-- 45 — Inventário de equipamentos da empresa (painel gerencial)
--
-- Por quê: o painel gerencial mostra quanto as obras PRECISAM de cada equipamento (o histograma
-- consolidado). Para saber se a empresa dá conta, falta o outro lado: quantos ela TEM. O
-- inventário vem da planilha do setor de equipamentos (uma linha por prefixo, com obra,
-- categoria, família e situação) e vira a régua desenhada no histograma.
--
-- Cada importação é uma linha nova (a última é a que vale). Os vínculos "equipamento do
-- histograma → família do inventário" que o app não acerta sozinho ficam na mesma linha.
--
--   itens     [[obra, prefixo, espécie, categoria, família, nome da família, fabricante, modelo, ano, situação], ...]
--   vinculos  {chave do equipamento no histograma: código da família | "" (sem vínculo)}
--
-- Só o desenvolvedor (papel admin) lê e grava — é o mesmo público do painel gerencial.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez sem problema.

create table if not exists public.inventario_equipamentos (
  id         uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  user_id    uuid default auth.uid(),
  arquivo    text,
  itens      jsonb not null default '[]'::jsonb,
  vinculos   jsonb not null default '{}'::jsonb
);

create index if not exists inventario_equipamentos_data_idx on public.inventario_equipamentos(created_at desc);

alter table public.inventario_equipamentos enable row level security;

drop policy if exists inventario_select on public.inventario_equipamentos;
create policy inventario_select on public.inventario_equipamentos for select using (public.has_role(auth.uid(),'admin'));

drop policy if exists inventario_insert on public.inventario_equipamentos;
create policy inventario_insert on public.inventario_equipamentos for insert with check (public.has_role(auth.uid(),'admin'));

drop policy if exists inventario_update on public.inventario_equipamentos;
create policy inventario_update on public.inventario_equipamentos for update using (public.has_role(auth.uid(),'admin'));

drop policy if exists inventario_delete on public.inventario_equipamentos;
create policy inventario_delete on public.inventario_equipamentos for delete using (public.has_role(auth.uid(),'admin'));

-- Conferência depois de rodar:
--   select id, created_at, arquivo, jsonb_array_length(itens) as itens from public.inventario_equipamentos order by created_at desc;
