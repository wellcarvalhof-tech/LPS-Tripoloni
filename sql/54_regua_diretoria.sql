-- 54 — Régua da frota também para a diretoria (painel gerencial)
--
-- Por quê: a régua do histograma consolidado vem do inventário de equipamentos
-- (tabela inventario_equipamentos, migração 45). Quem entra só com o painel (diretoria)
-- lê essa tabela pela política "inventario_painel", que a migração 49 só cria SE a tabela
-- já existia quando ela rodou. Se a 45 rodou depois da 49 — ou não rodou —, a diretoria
-- recebe zero linhas e o painel dela fica sem régua, enquanto o desenvolvedor vê a régua
-- normalmente (ele lê pela política de admin, ou pelo inventário guardado no navegador).
--
-- Esta migração garante a tabela, as políticas de admin e a de leitura do painel.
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

-- leitura para quem tem o painel liberado (diretoria)
drop policy if exists inventario_painel on public.inventario_equipamentos;
create policy inventario_painel on public.inventario_equipamentos for select using ((select public.painel_liberado()));

-- Conferência: deve mostrar as 5 políticas e, em "inventarios", pelo menos 1.
-- Se "inventarios" der 0, o inventário está só no navegador do desenvolvedor: abra o painel
-- gerencial com o seu usuário (versão lps-v340 ou mais nova) que ele sobe sozinho para o banco.
select 'politica' as o_que, policyname as detalhe from pg_policies
 where schemaname = 'public' and tablename = 'inventario_equipamentos'
union all
select 'inventarios', count(*)::text from public.inventario_equipamentos
union all
select 'itens no ultimo', coalesce((select jsonb_array_length(itens)::text from public.inventario_equipamentos order by created_at desc limit 1),'0');
