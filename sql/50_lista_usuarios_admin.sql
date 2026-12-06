-- 50 — Lista de usuários da plataforma, para a tela Acessos (só o desenvolvedor)
--
-- O app não enxerga a tabela de contas (auth.users) — e não deve. Esta função devolve, só para
-- quem tem o perfil desenvolvedor (admin), o e-mail de cada conta, quando foi criada, o último
-- acesso e se a conta é desenvolvedor. Para qualquer outra pessoa ela dá erro.
--
-- Não altera nada. Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.

create or replace function public.admin_listar_usuarios()
returns table(id uuid, email text, criado_em timestamptz, ultimo_acesso timestamptz, admin boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.has_role(auth.uid(), 'admin') then
    raise exception 'Só o desenvolvedor pode listar os usuários.' using errcode = '42501';
  end if;
  return query
    select u.id, lower(u.email)::text, u.created_at, u.last_sign_in_at, public.has_role(u.id, 'admin')
      from auth.users u
     where u.email is not null
     order by lower(u.email);
end $$;

revoke all on function public.admin_listar_usuarios() from public, anon;
grant execute on function public.admin_listar_usuarios() to authenticated;

-- Conferência: rodando aqui no editor (sem login do app) a função recusa — é o esperado.
-- Para ver a lista daqui:  select lower(email), created_at, last_sign_in_at from auth.users order by 1;
select 'admin_listar_usuarios criada' as ok;
