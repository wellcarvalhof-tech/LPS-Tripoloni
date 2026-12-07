-- 53 — Backup de segurança automático (de 6 em 6 horas) e backup sob demanda
--
-- Por quê: um cenário foi gravado por cima e o "voltar ao estado anterior" do histórico não
-- conseguiu desfazer. A auditoria guarda o antes/depois de cada gravação, mas não é um retrato
-- da obra inteira num momento. Aqui fica esse retrato.
--
-- O que faz:
--   - Tabela `backups`: um retrato completo de cada obra (a linha da obra e TODAS as tabelas
--     com coluna obra_id — serviços, lotes, quantidades, cenários, recursos, apontamentos,
--     produção, apoio, estacas, planos, restrições...). Tabelas novas entram sozinhas.
--   - Todo dia às 03:00, 09:00, 15:00 e 21:00 (horário de Brasília) o banco gera o backup de
--     todas as obras. Obra que não mudou desde o último backup não gera linha nova (compara
--     por hash) — assim o banco não enche com cópias iguais.
--   - Mais um retrato "geral" (obra_id vazio): inventário de equipamentos e configuração do
--     painel gerencial.
--   - O botão "Backup" da faixa superior do app chama backup_exportar(): grava um backup
--     "manual" (se mudou) e devolve o arquivo para baixar.
--   - Guarda 30 dias de backups automáticos e 90 dias dos manuais. O último de cada obra
--     nunca é apagado, mesmo velho — nem se a obra for excluída (obra_id não tem FK de
--     propósito: o backup sobrevive à obra).
--
-- Quem vê: membro da obra vê os backups dela; desenvolvedor (admin) vê todos. Ninguém grava
-- nem apaga direto — só pelas funções.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez sem problema.
-- Se o passo do pg_cron der "permission denied", ligue a extensão em
-- Database → Extensions → pg_cron (ou Integrations → Cron) e rode o arquivo de novo.

create table if not exists public.backups (
  id        bigint generated always as identity primary key,
  em        timestamptz not null default now(),
  tipo      text not null default 'auto',      -- auto | manual
  obra_id   uuid,                              -- null = dados gerais (inventário, painel)
  obra_nome text,
  email     text,
  hash      text not null,
  tamanho   integer,
  dados     jsonb not null
);
create index if not exists backups_obra_em_idx on public.backups (obra_id, em desc);
alter table public.backups enable row level security;

drop policy if exists backups_select on public.backups;
create policy backups_select on public.backups for select to authenticated
  using ((obra_id is not null and public.is_obra_member(obra_id)) or public.has_role(auth.uid(),'admin'));

-- Retrato de uma obra: a linha de `obras` + cada tabela pública com coluna obra_id.
create or replace function public.backup_dados_obra(_obra uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t   text;
  r   jsonb;
  tab jsonb := '{}'::jsonb;
  ob  jsonb;
begin
  select to_jsonb(o) into ob from public.obras o where o.id = _obra;
  if ob is null then return null; end if;
  for t in
    select c.table_name
      from information_schema.columns c
      join information_schema.tables tb
        on tb.table_schema = c.table_schema and tb.table_name = c.table_name and tb.table_type = 'BASE TABLE'
     where c.table_schema = 'public' and c.column_name = 'obra_id'
       and c.table_name not in ('backups','auditoria','presenca','edicao_travas')
       and c.table_name not like 'bkp\_%'
     order by c.table_name
  loop
    execute format('select coalesce(jsonb_agg(to_jsonb(x) order by x::text), ''[]''::jsonb) from public.%I x where x.obra_id = $1', t)
       into r using _obra;
    tab := tab || jsonb_build_object(t, r);
  end loop;
  return jsonb_build_object('formato','lps-backup','versao',1,'gerado_em',now(),
                            'obra_id',_obra,'obra_nome',ob->>'nome','obra',ob,'tabelas',tab);
end $$;

-- Dados que não são de uma obra só.
create or replace function public.backup_dados_gerais()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t   text;
  r   jsonb;
  tab jsonb := '{}'::jsonb;
begin
  foreach t in array array['inventario_equipamentos','painel_config','painel_acessos'] loop
    if to_regclass('public.'||t) is not null then
      execute format('select coalesce(jsonb_agg(to_jsonb(x) order by x::text), ''[]''::jsonb) from public.%I x', t) into r;
      tab := tab || jsonb_build_object(t, r);
    end if;
  end loop;
  return jsonb_build_object('formato','lps-backup','versao',1,'gerado_em',now(),'geral',true,'tabelas',tab);
end $$;

-- Grava o retrato se ele mudou desde o último daquela obra. Devolve true se gravou.
create or replace function public.backup_grava(_obra uuid, _nome text, _tipo text, _email text, _d jsonb)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  h   text := md5(coalesce(_d->'obra','null'::jsonb)::text || (_d->'tabelas')::text);
  ult text;
begin
  select b.hash into ult from public.backups b
   where b.obra_id is not distinct from _obra
   order by b.em desc limit 1;
  if ult is not distinct from h then return false; end if;
  insert into public.backups(tipo, obra_id, obra_nome, email, hash, tamanho, dados)
       values (_tipo, _obra, _nome, _email, h, length(_d::text), _d);
  return true;
end $$;

-- O backup agendado: todas as obras + dados gerais, e a limpeza dos antigos.
create or replace function public.backup_gerar(_tipo text default 'auto')
returns integer language plpgsql security definer set search_path = public as $$
declare
  o record;
  d jsonb;
  n integer := 0;
begin
  for o in select id, nome from public.obras order by nome loop
    begin
      d := public.backup_dados_obra(o.id);
      if d is not null and public.backup_grava(o.id, o.nome, _tipo, null, d) then n := n + 1; end if;
    exception when others then
      raise warning 'backup da obra % falhou: %', o.nome, sqlerrm;   -- uma obra com problema não derruba as outras
    end;
  end loop;
  if public.backup_grava(null, '(dados gerais)', _tipo, null, public.backup_dados_gerais()) then n := n + 1; end if;

  delete from public.backups b
   where ((b.tipo = 'auto' and b.em < now() - interval '30 days')
       or (b.tipo <> 'auto' and b.em < now() - interval '90 days'))
     and b.id not in (select distinct on (x.obra_id) x.id from public.backups x order by x.obra_id, x.em desc);
  return n;
end $$;

-- Botão "Backup" do app: só para quem é da obra. Grava (se mudou) e devolve o retrato.
create or replace function public.backup_exportar(_obra uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  d       jsonb;
  v_email text;
begin
  if auth.uid() is null then raise exception 'sem sessão'; end if;
  if not public.is_obra_member(_obra) then raise exception 'sem acesso a esta obra'; end if;
  d := public.backup_dados_obra(_obra);
  if d is null then raise exception 'obra não encontrada'; end if;
  select lower(u.email) into v_email from auth.users u where u.id = auth.uid();
  perform public.backup_grava(_obra, d->>'obra_nome', 'manual', v_email, d);
  return d;
end $$;

revoke all on function public.backup_dados_obra(uuid) from public, anon, authenticated;
revoke all on function public.backup_dados_gerais() from public, anon, authenticated;
revoke all on function public.backup_grava(uuid,text,text,text,jsonb) from public, anon, authenticated;
revoke all on function public.backup_gerar(text) from public, anon, authenticated;
revoke all on function public.backup_exportar(uuid) from public, anon;
grant execute on function public.backup_exportar(uuid) to authenticated;

-- Agendamento: 0,6,12,18 UTC = 21,3,9,15 h em Brasília (UTC-3).
create extension if not exists pg_cron;
do $$
begin
  if exists (select 1 from cron.job where jobname = 'lps-backup-6h') then
    perform cron.unschedule('lps-backup-6h');
  end if;
  perform cron.schedule('lps-backup-6h', '0 0,6,12,18 * * *', 'select public.backup_gerar(''auto'')');
end $$;

-- Primeiro backup agora, sem esperar o horário.
select public.backup_gerar('auto') as obras_com_backup_novo;

-- Para conferir depois (só leitura):
--   select jobid, jobname, schedule, active from cron.job where jobname = 'lps-backup-6h';
--   select status, start_time, end_time, return_message from cron.job_run_details
--    where jobid = (select jobid from cron.job where jobname = 'lps-backup-6h') order by start_time desc limit 10;
--   select obra_nome, tipo, em, pg_size_pretty(tamanho::bigint) from public.backups order by em desc limit 30;
--   select pg_size_pretty(pg_total_relation_size('public.backups')) as espaco_usado;
