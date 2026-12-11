-- 56 — No banco, só o backup automático: 1 por dia, às 03h
--
-- Decisão (dez/2026): a tabela `backups` guarda SÓ o backup automático diário. O botão
-- 🛡 Backup do app baixa os arquivos para o computador de quem clica — o backup completo
-- (.json) e a planilha do pacote da obra (.xlsx) — e NÃO grava mais nada no banco. Os
-- arquivos baixados ficam com o usuário (OneDrive, pasta da obra).
--
-- O que faz:
--   1. backup_exportar (chamada pelo botão) passa a só devolver o retrato da obra, sem gravar
--      a cópia "manual" na tabela `backups`. As permissões continuam as mesmas: só quem é
--      membro da obra baixa.
--   2. Garante UM agendamento de backup: 'lps-backup-diario', às 06:00 UTC = 03:00 de
--      Brasília. Qualquer outro agendamento que chame backup_gerar é desligado.
--   3. Mostra os agendamentos que ficaram, para conferir.
--
-- Não apaga nenhum backup. Os manuais que já existem saem sozinhos com 30 dias (regra da
-- sql/55). Rode a sql/55 antes, se ainda não rodou.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez.

-- 1. O botão baixa, não grava
create or replace function public.backup_exportar(_obra uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare d jsonb;
begin
  if auth.uid() is null then raise exception 'sem sessão'; end if;
  if not public.is_obra_member(_obra) then raise exception 'sem acesso a esta obra'; end if;
  d := public.backup_dados_obra(_obra);
  if d is null then raise exception 'obra não encontrada'; end if;
  return d;   -- sem backup_grava: o arquivo fica com o usuário, não no banco
end $$;
revoke all on function public.backup_exportar(uuid) from public, anon;
grant execute on function public.backup_exportar(uuid) to authenticated;

-- 2. Um agendamento só, às 03h de Brasília
do $$
declare j record;
begin
  for j in select jobid, jobname from cron.job
            where command ilike '%backup_gerar%' and coalesce(jobname,'') <> 'lps-backup-diario' loop
    perform cron.unschedule(j.jobid);
  end loop;
  if exists (select 1 from cron.job where jobname = 'lps-backup-diario') then
    perform cron.unschedule('lps-backup-diario');
  end if;
  perform cron.schedule('lps-backup-diario', '0 6 * * *', 'select public.backup_gerar(''auto'')');
end $$;

-- 3. Conferência: deve aparecer UMA linha, lps-backup-diario, "0 6 * * *" (06 UTC = 03h Brasília)
select jobid, jobname, schedule, command, active
  from cron.job
 where command ilike '%backup%'
 order by jobname;
