-- 64 — Recurso novo em período de teste: só para quem está na lista, até ser liberado a todos
--
-- O envio ao responsável (sql/63) começa fechado. A trava é aqui no banco, não só na tela: quem não
-- está na lista não lê nem grava contatos, envios, respostas e ações, mesmo fora do sistema.
--
-- Incluir alguém no teste (não salvar e-mail em arquivo do repositório, que é público):
--   update public.recursos_teste set emails = array_append(emails, 'pessoa@empresa') where recurso = 'envio_responsavel';
-- Liberar para todos os usuários das obras:
--   update public.recursos_teste set liberado_todos = true where recurso = 'envio_responsavel';
--
-- Pode rodar mais de uma vez: a lista e a liberação que já existirem são mantidas.

create table if not exists public.recursos_teste (
  recurso        text primary key,
  liberado_todos boolean not null default false,
  emails         text[]  not null default '{}'
);
alter table public.recursos_teste enable row level security;
revoke all on public.recursos_teste from anon, authenticated;   -- ninguém lê a lista pela API
insert into public.recursos_teste(recurso) values ('envio_responsavel') on conflict do nothing;

-- 'todos' = liberado; 'teste' = só porque a pessoa está na lista; nulo = não tem acesso.
create or replace function public.recurso_estado(_recurso text)
returns text language sql stable security definer set search_path = public, pg_temp as $$
  select case when t.liberado_todos then 'todos'
              when exists (select 1 from unnest(t.emails) e where lower(trim(e)) = public.meu_email()) then 'teste' end
    from public.recursos_teste t where t.recurso = _recurso and auth.uid() is not null;
$$;
revoke all on function public.recurso_estado(text) from public, anon;
grant execute on function public.recurso_estado(text) to authenticated;

-- Políticas restritivas: somam-se às que já existem (a pessoa precisa passar nas duas).
drop policy if exists contatos_teste on public.contatos;
create policy contatos_teste on public.contatos as restrictive for all to authenticated
  using ((select public.recurso_estado('envio_responsavel')) is not null)
  with check ((select public.recurso_estado('envio_responsavel')) is not null);
drop policy if exists restricao_envios_teste on public.restricao_envios;
create policy restricao_envios_teste on public.restricao_envios as restrictive for all to authenticated
  using ((select public.recurso_estado('envio_responsavel')) is not null)
  with check ((select public.recurso_estado('envio_responsavel')) is not null);
drop policy if exists restricao_respostas_teste on public.restricao_respostas;
create policy restricao_respostas_teste on public.restricao_respostas as restrictive for all to authenticated
  using ((select public.recurso_estado('envio_responsavel')) is not null)
  with check ((select public.recurso_estado('envio_responsavel')) is not null);
-- As restrições seguem iguais para todos; só as linhas do tipo ação ficam fechadas.
drop policy if exists restricoes_acao_teste on public.restricoes;
create policy restricoes_acao_teste on public.restricoes as restrictive for all to authenticated
  using (tipo = 'restricao' or (select public.recurso_estado('envio_responsavel')) is not null)
  with check (tipo = 'restricao' or (select public.recurso_estado('envio_responsavel')) is not null);

notify pgrst, 'reload schema';
