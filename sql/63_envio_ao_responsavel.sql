-- 63 — Envio de restrições e ações ao responsável, com resposta por link
--
-- O que muda:
--   restricoes.tipo      : 'restricao' (tudo o que já existe) ou 'acao'. Ação fica na mesma lista do
--                          Médio Prazo, mas fora do IRR.
--   contatos             : nome, função, WhatsApp e e-mail dos responsáveis de cada obra.
--                          Só quem edita a obra lê e grava (telefone é dado pessoal).
--   restricao_envios     : cada mensagem preparada — para quem, por qual canal, com quais itens.
--                          O código do link NÃO fica gravado, só o resumo dele (sha256).
--   restricao_respostas  : o que o responsável respondeu. Não altera a restrição: espera a decisão
--                          de quem planeja.
--
-- Quem abre o link não tem login. Ele só alcança duas funções, resposta_abrir e resposta_enviar, e
-- só os itens daquele envio. Nenhuma tabela fica aberta para acesso sem login. O link vale 90 dias.
--
-- O backup das 03h e o botão de backup incluem as tabelas sozinhos (leem toda tabela com obra_id).
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.

alter table public.restricoes add column if not exists tipo text not null default 'restricao';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'restricoes_tipo_chk') then
    alter table public.restricoes add constraint restricoes_tipo_chk check (tipo in ('restricao','acao'));
  end if;
end $$;

create table if not exists public.contatos (
  id         uuid primary key default gen_random_uuid(),
  obra_id    uuid not null references public.obras(id) on delete cascade,
  nome       text not null check (length(trim(nome)) between 1 and 120),
  funcao     text,
  whatsapp   text,
  email      text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists contatos_obra_idx on public.contatos(obra_id);

create table if not exists public.restricao_envios (
  id           uuid primary key default gen_random_uuid(),
  obra_id      uuid not null references public.obras(id) on delete cascade,
  nome         text not null,
  canal        text check (canal in ('whatsapp','email','teams','copia')),
  itens        uuid[] not null check (cardinality(itens) between 1 and 200),
  token_hash   text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  criado_por   text,
  created_at   timestamptz not null default now(),
  enviado_em   timestamptz,
  aberto_em    timestamptz,
  valido_ate   timestamptz not null default now() + interval '90 days'
);
create index if not exists restricao_envios_obra_idx on public.restricao_envios(obra_id);

create table if not exists public.restricao_respostas (
  id            uuid primary key default gen_random_uuid(),
  obra_id       uuid not null references public.obras(id) on delete cascade,
  restricao_id  uuid not null references public.restricoes(id) on delete cascade,
  envio_id      uuid references public.restricao_envios(id) on delete set null,
  nome          text not null,
  resposta      text not null check (resposta in ('concluida','andamento','prazo')),
  data          date,
  comentario    text,
  created_at    timestamptz not null default now(),
  decisao       text check (decisao in ('aceita','recusada','substituida')),
  decidido_por  text,
  decidido_em   timestamptz
);
create index if not exists restricao_respostas_obra_idx on public.restricao_respostas(obra_id);
create index if not exists restricao_respostas_item_idx on public.restricao_respostas(restricao_id);
create index if not exists restricao_respostas_envio_idx on public.restricao_respostas(envio_id);

alter table public.contatos            enable row level security;
alter table public.restricao_envios    enable row level security;
alter table public.restricao_respostas enable row level security;

revoke all on public.contatos, public.restricao_envios, public.restricao_respostas from anon, authenticated;
grant select, insert, update, delete on public.contatos         to authenticated;
grant select, insert, delete          on public.restricao_envios to authenticated;
grant update (canal, enviado_em)      on public.restricao_envios to authenticated;
grant select                          on public.restricao_respostas to authenticated;
grant update (decisao, decidido_por, decidido_em) on public.restricao_respostas to authenticated;

drop policy if exists contatos_editor on public.contatos;
create policy contatos_editor on public.contatos for all to authenticated
  using (public.is_obra_editor(obra_id)) with check (public.is_obra_editor(obra_id));

drop policy if exists restricao_envios_select on public.restricao_envios;
create policy restricao_envios_select on public.restricao_envios for select to authenticated
  using (public.is_obra_member(obra_id));
drop policy if exists restricao_envios_write on public.restricao_envios;
create policy restricao_envios_write on public.restricao_envios for all to authenticated
  using (public.is_obra_editor(obra_id)) with check (public.is_obra_editor(obra_id));

drop policy if exists restricao_respostas_select on public.restricao_respostas;
create policy restricao_respostas_select on public.restricao_respostas for select to authenticated
  using (public.is_obra_member(obra_id));
drop policy if exists restricao_respostas_update on public.restricao_respostas;
create policy restricao_respostas_update on public.restricao_respostas for update to authenticated
  using (public.is_obra_editor(obra_id)) with check (public.is_obra_editor(obra_id));

-- O que a página do responsável mostra. Só os itens do envio, e só os campos de que ela precisa.
create or replace function public.resposta_abrir(_token text)
returns jsonb language plpgsql volatile security definer set search_path = public, pg_temp as $$
declare e public.restricao_envios; v_obra text; v_itens jsonb;
begin
  if _token is null or length(_token) not between 20 and 64 then return null; end if;
  select * into e from public.restricao_envios
   where token_hash = encode(sha256(convert_to(_token,'UTF8')),'hex') and valido_ate > now();
  if e.id is null then return null; end if;
  if e.aberto_em is null then update public.restricao_envios set aberto_em = now() where id = e.id; end if;
  select nome into v_obra from public.obras where id = e.obra_id;
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', r.id, 'codigo', r.codigo, 'tipo', r.tipo, 'descricao', r.descricao,
           'local', nullif(concat_ws(' / ', coalesce(l.nome, r.local), coalesce(s.nome, r.pacote)), ''),
           'prazo', r.data_prazo, 'impacto', r.data_impacto,
           'encerrada', r.status in ('removida','cancelada'),
           'ultima', (select jsonb_build_object('resposta',x.resposta,'data',x.data,'comentario',x.comentario,
                                                'em',x.created_at,'decisao',x.decisao)
                        from public.restricao_respostas x where x.restricao_id = r.id
                       order by x.created_at desc limit 1))
         order by coalesce(r.data_prazo, r.data_impacto) nulls last, r.codigo), '[]'::jsonb)
    into v_itens
    from public.restricoes r
    left join public.lotes l    on l.id = r.lote_id
    left join public.servicos s on s.id = r.servico_id
   where r.id = any(e.itens) and r.obra_id = e.obra_id;
  return jsonb_build_object('obra', v_obra, 'nome', e.nome, 'itens', v_itens,
                            'hoje', (now() at time zone 'America/Sao_Paulo')::date);
end $$;

-- A resposta entra como informação. Quem planeja confirma, e só então a restrição muda.
create or replace function public.resposta_enviar(_token text, _item uuid, _resposta text, _data date, _comentario text)
returns jsonb language plpgsql volatile security definer set search_path = public, pg_temp as $$
declare e public.restricao_envios; r public.restricoes; v_hoje date; v_com text;
begin
  if _token is null or length(_token) not between 20 and 64 then
    return jsonb_build_object('ok',false,'erro','Este link não vale mais.'); end if;
  select * into e from public.restricao_envios
   where token_hash = encode(sha256(convert_to(_token,'UTF8')),'hex') and valido_ate > now() for update;
  if e.id is null then return jsonb_build_object('ok',false,'erro','Este link não vale mais.'); end if;
  if _item is null or not (_item = any(e.itens)) then
    return jsonb_build_object('ok',false,'erro','Item não encontrado neste link.'); end if;
  select * into r from public.restricoes where id = _item and obra_id = e.obra_id;
  if r.id is null then return jsonb_build_object('ok',false,'erro','Este item foi excluído.'); end if;
  if r.status in ('removida','cancelada') then
    return jsonb_build_object('ok',false,'erro','Este item já foi encerrado pelo planejamento.'); end if;

  v_hoje := (now() at time zone 'America/Sao_Paulo')::date;
  v_com  := nullif(left(trim(coalesce(_comentario,'')),500),'');
  if _resposta = 'concluida' then
    if _data is null or _data > v_hoje or _data < date '2020-01-01' then
      return jsonb_build_object('ok',false,'erro','Informe a data em que foi concluída (até hoje).'); end if;
  elsif _resposta = 'prazo' then
    if _data is null or _data < v_hoje or _data > v_hoje + 730 then
      return jsonb_build_object('ok',false,'erro','Informe a nova data, de hoje em diante.'); end if;
    if v_com is null then return jsonb_build_object('ok',false,'erro','Escreva o motivo do novo prazo.'); end if;
  elsif _resposta = 'andamento' then _data := null;
  else return jsonb_build_object('ok',false,'erro','Escolha uma das opções.'); end if;

  if (select count(*) from public.restricao_respostas where envio_id = e.id and created_at > now() - interval '1 day') >= 100 then
    return jsonb_build_object('ok',false,'erro','Muitas respostas por hoje. Tente amanhã.'); end if;

  update public.restricao_respostas set decisao = 'substituida', decidido_em = now()
   where restricao_id = r.id and decisao is null;
  insert into public.restricao_respostas(obra_id, restricao_id, envio_id, nome, resposta, data, comentario)
  values (e.obra_id, r.id, e.id, e.nome, _resposta, _data, v_com);
  return jsonb_build_object('ok',true);
end $$;

revoke all on function public.resposta_abrir(text) from public;
revoke all on function public.resposta_enviar(text,uuid,text,date,text) from public;
grant execute on function public.resposta_abrir(text) to anon, authenticated;
grant execute on function public.resposta_enviar(text,uuid,text,date,text) to anon, authenticated;

notify pgrst, 'reload schema';

-- Conferência: deve trazer 5 políticas e 2 funções
select (select count(*) from pg_policies where schemaname='public'
         and tablename in ('contatos','restricao_envios','restricao_respostas')) as politicas,
       (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
         where n.nspname='public' and p.proname in ('resposta_abrir','resposta_enviar')) as funcoes;
