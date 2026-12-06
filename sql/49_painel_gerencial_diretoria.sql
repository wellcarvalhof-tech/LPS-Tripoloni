-- 49 — Painel gerencial para a diretoria (acesso só ao painel, só leitura)
--
-- Até a lps-v293 o painel gerencial era só do desenvolvedor. Esta migração cria um acesso
-- separado, SÓ ao painel:
--
--   painel_acessos  — os e-mails que podem abrir o painel (liberados pelo desenvolvedor);
--   painel_config   — uma linha só: quais obras entram no painel e o que aparece nele
--                     (abas, filtros, informações) e a visão inicial. Vale para todos.
--
-- Quem está em painel_acessos ganha LEITURA dos dados que o painel usa, só das obras
-- escolhidas em painel_config, sem virar membro delas: não aparece em Acessos da obra, não
-- vê a obra na lista de obras e não grava nada (nenhuma policy de escrita é criada).
--
-- Atenção: o que se esconde no painel (por exemplo os valores em R$) é escondido na TELA. O
-- banco libera a leitura dos dados das obras escolhidas — quem souber usar a API do Supabase
-- com a própria conta consegue ler esses dados. Libere o painel para quem pode ver as obras.
--
-- A criação de conta continua só por convite (migração 34): o e-mail liberado aqui também
-- passa a poder criar a conta.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.
--
-- DESFAZER (tira todo acesso de quem só tinha o painel):
--   drop table if exists public.painel_acessos cascade;   -- as policies "_painel" deixam de liberar
--   (e rode de novo a migração 34 para voltar a função do cadastro ao que era)

-- 1. Tabelas ---------------------------------------------------------------------------
create table if not exists public.painel_acessos (
  email      text primary key check (email = lower(trim(email)) and email <> ''),
  nome       text,
  ativo      boolean not null default true,
  criado_em  timestamptz not null default now(),
  criado_por uuid default auth.uid()
);
alter table public.painel_acessos enable row level security;

create table if not exists public.painel_config (
  id            int primary key default 1 check (id = 1),
  config        jsonb not null default '{}'::jsonb,
  atualizado_em timestamptz not null default now(),
  atualizado_por uuid
);
alter table public.painel_config enable row level security;
insert into public.painel_config(id) values (1) on conflict do nothing;

-- 2. Funções ---------------------------------------------------------------------------
create or replace function public.meu_email()
returns text language sql stable security definer set search_path = public as $$
  select lower(email) from auth.users where id = auth.uid()
$$;

-- o usuário logado tem o painel liberado?
create or replace function public.painel_liberado()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.painel_acessos a where a.ativo and a.email = public.meu_email())
$$;

-- a obra está no painel? (todas, ou a lista escolhida)
create or replace function public.painel_obra_ok(_obra_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.painel_config c where c.id = 1 and (
           coalesce((c.config->>'todasObras')::boolean, false)
           or (jsonb_typeof(c.config->'obras') = 'array' and c.config->'obras' ? _obra_id::text)))
$$;

-- 3. Quem gerencia: só o desenvolvedor. A pessoa enxerga a própria linha (o app usa isso
--    para saber se mostra o botão do painel).
drop policy if exists painel_acessos_admin on public.painel_acessos;
create policy painel_acessos_admin on public.painel_acessos for all
  using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));
drop policy if exists painel_acessos_proprio on public.painel_acessos;
create policy painel_acessos_proprio on public.painel_acessos for select
  using (email = (select public.meu_email()));

drop policy if exists painel_config_admin on public.painel_config;
create policy painel_config_admin on public.painel_config for all
  using (public.has_role(auth.uid(),'admin')) with check (public.has_role(auth.uid(),'admin'));
drop policy if exists painel_config_le on public.painel_config;
create policy painel_config_le on public.painel_config for select
  using ((select public.painel_liberado()));

-- 4. Leitura do painel nas tabelas das obras -------------------------------------------
--    "(select public.painel_liberado())" roda uma vez por consulta, não por linha: para
--    quem não tem o painel, a policy cai fora sem custo.
drop policy if exists obras_painel on public.obras;
create policy obras_painel on public.obras for select
  using ((select public.painel_liberado()) and public.painel_obra_ok(id));

do $blk$
declare t text;
begin
  foreach t in array array[
    'servicos','lotes','lote_servico','recursos','apontamento_recursos','cenarios',
    'producao_diaria','apoio_admin','rdo_dia','restricoes','planos_semanais','compromissos'] loop
    if to_regclass('public.'||t) is null then continue; end if;
    execute format('drop policy if exists %I on public.%I;', t||'_painel', t);
    execute format('create policy %I on public.%I for select using ((select public.painel_liberado()) and public.painel_obra_ok(obra_id));', t||'_painel', t);
  end loop;
  -- inventário de equipamentos (migração 45): a régua da frota
  if to_regclass('public.inventario_equipamentos') is not null then
    execute 'drop policy if exists inventario_painel on public.inventario_equipamentos;';
    execute 'create policy inventario_painel on public.inventario_equipamentos for select using ((select public.painel_liberado()));';
  end if;
end $blk$;

-- 5. Cadastro só por convite: o e-mail liberado no painel também pode criar a conta -----
create or replace function public.email_liberado_para_cadastro(_email text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.obra_convites where lower(email) = lower(_email))
      or exists (select 1 from public.obra_membros  where lower(email) = lower(_email))
      or exists (select 1 from public.painel_acessos where email = lower(trim(_email)) and ativo);
$$;
revoke all on function public.email_liberado_para_cadastro(text) from public, anon, authenticated;

-- 6. Conferência ------------------------------------------------------------------------
select tablename, policyname from pg_policies
 where schemaname = 'public' and (policyname like '%painel%')
 order by tablename;
