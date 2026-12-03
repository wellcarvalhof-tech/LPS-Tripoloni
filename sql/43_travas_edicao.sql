-- 43 — Trava de edição por tela
--
-- Por quê: duas pessoas mexendo na mesma tela da mesma obra (Lotes & Quantidades, Matriz
-- Tempo-Caminho, Orçamento…) gravam uma por cima da outra — quem salva por último apaga o
-- trabalho de quem salvou antes, e ninguém fica sabendo.
--
-- Como funciona:
--   - Quem abre uma tela de edição pega a trava daquela tela daquela obra (uma linha por
--     obra + área). Quem chega depois vê quem está editando e fica só visualizando.
--   - O app de quem tem a trava dá sinal de vida a cada 30 s. A trava cai sozinha 2 min
--     depois do último sinal (fechou o navegador, caiu a internet) ou 15 min depois da última
--     vez que a pessoa mexeu na tela — menos quando ela tem alteração NÃO SALVA: aí a trava
--     fica, pra ninguém assumir em cima de trabalho que ainda não foi gravado.
--   - Planejador da obra e desenvolvedor podem assumir a edição na hora (_forcar).
--
-- A disputa é decidida aqui dentro, com a linha travada (FOR UPDATE): dois usuários abrindo
-- a mesma tela no mesmo segundo não ficam os dois com a edição.
--
-- Ninguém escreve na tabela direto: só pelas funções abaixo.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez sem problema.

create table if not exists public.edicao_travas (
  obra_id   uuid not null references public.obras(id) on delete cascade,
  area      text not null,
  user_id   uuid not null,
  email     text,
  desde     timestamptz not null default now(),
  visto_em  timestamptz not null default now(),
  ativo_em  timestamptz not null default now(),
  pendente  boolean not null default false,
  primary key (obra_id, area)
);
alter table public.edicao_travas enable row level security;

drop policy if exists edicao_travas_select on public.edicao_travas;
create policy edicao_travas_select on public.edicao_travas for select to authenticated
  using (public.is_obra_member(obra_id) or public.has_role(auth.uid(),'admin'));

-- Pega (ou renova) a trava. Devolve se ficou com você e, se não, quem está com ela.
--   _ativo    = você mexeu na tela desde o último sinal
--   _pendente = você tem alteração não salva nesta tela
--   _forcar   = assumir mesmo com outra pessoa editando (só planejador/desenvolvedor)
drop function if exists public.trava_pegar(uuid,text,text,boolean,boolean,boolean);
create or replace function public.trava_pegar(_obra_id uuid, _area text, _email text,
    _ativo boolean default true, _pendente boolean default false, _forcar boolean default false)
returns table(minha boolean, dono uuid, dono_email text, dono_desde timestamptz,
              dono_ativo timestamptz, dono_pendente boolean)
language plpgsql security definer set search_path = public as $$
declare
  t public.edicao_travas;
  uid uuid := auth.uid();
  livre boolean;
begin
  if uid is null then raise exception 'sem sessão'; end if;
  if not public.is_obra_editor(_obra_id) then
    raise exception 'sem permissão de edição nesta obra';
  end if;

  insert into public.edicao_travas(obra_id, area, user_id, email)
       values (_obra_id, _area, uid, _email)
  on conflict (obra_id, area) do nothing;

  select * into t from public.edicao_travas e
   where e.obra_id = _obra_id and e.area = _area
   for update;

  livre := t.user_id = uid
        or t.visto_em < now() - interval '2 minutes'
        or (not t.pendente and t.ativo_em < now() - interval '15 minutes');

  if livre or (_forcar and public.is_obra_planejador(_obra_id)) then
    update public.edicao_travas e set
      user_id  = uid,
      email    = _email,
      desde    = case when t.user_id = uid then t.desde else now() end,
      visto_em = now(),
      ativo_em = case when t.user_id <> uid or _ativo then now() else t.ativo_em end,
      pendente = coalesce(_pendente, false)
     where e.obra_id = _obra_id and e.area = _area
    returning * into t;
    return query select true, t.user_id, t.email, t.desde, t.ativo_em, t.pendente;
  else
    return query select false, t.user_id, t.email, t.desde, t.ativo_em, t.pendente;
  end if;
end $$;

-- Solta a trava (saiu da tela). Só a sua.
create or replace function public.trava_soltar(_obra_id uuid, _area text)
returns void language sql security definer set search_path = public as $$
  delete from public.edicao_travas
   where obra_id = _obra_id and area = _area and user_id = auth.uid();
$$;

revoke all on function public.trava_pegar(uuid,text,text,boolean,boolean,boolean) from public;
revoke all on function public.trava_soltar(uuid,text) from public;
grant execute on function public.trava_pegar(uuid,text,text,boolean,boolean,boolean) to authenticated;
grant execute on function public.trava_soltar(uuid,text) to authenticated;
