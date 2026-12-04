-- 44 — Gestão das sugestões (painel gerencial)
--
-- Por quê: a 39 guarda a sugestão e o estado dela, mas não QUANDO o estado mudou. Sem isso não
-- dá pra medir nada do acompanhamento — quanto tempo uma sugestão espera a primeira resposta,
-- quanto leva pra ser feita, quantas foram feitas por mês. Esta migração passa a carimbar cada
-- mudança de estado, e acrescenta o que o desenvolvedor usa pra organizar a fila.
--
--   prioridade  alta | media | baixa (em branco = não classificada)
--   categoria   melhoria | erro | nova (função nova)
--   versao      versão do sistema em que a sugestão foi entregue (ex.: lps-v264)
--   status_em   quando o estado mudou pela última vez
--   feita_em    quando passou para "feita" (volta a vazio se sair de "feita")
--   historico   [{status, em, por}] — cada mudança de estado, na ordem
--
-- O carimbo é feito por gatilho no banco, e não pelo app: assim a data é a do servidor e vale
-- para qualquer caminho de gravação.
--
-- Estados usados pelo app: nova | analisando | fazendo (em implementação) | feita | recusada.
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez sem problema. Depende da 39.

alter table public.sugestoes add column if not exists prioridade text;
alter table public.sugestoes add column if not exists categoria  text;
alter table public.sugestoes add column if not exists versao     text;
alter table public.sugestoes add column if not exists status_em  timestamptz;
alter table public.sugestoes add column if not exists feita_em   timestamptz;
alter table public.sugestoes add column if not exists historico  jsonb not null default '[]'::jsonb;

comment on column public.sugestoes.prioridade is 'alta | media | baixa';
comment on column public.sugestoes.categoria  is 'melhoria | erro | nova';
comment on column public.sugestoes.versao     is 'Versão do sistema em que foi entregue.';
comment on column public.sugestoes.status_em  is 'Última mudança de estado (carimbo do servidor).';
comment on column public.sugestoes.feita_em   is 'Quando passou para feita.';
comment on column public.sugestoes.historico  is '[{status, em, por}] — mudanças de estado.';

create or replace function public.sugestoes_carimbo_status()
returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.status_em := coalesce(new.status_em, now());
    new.historico := jsonb_build_array(jsonb_build_object('status', new.status, 'em', now(), 'por', auth.uid()));
    if new.status = 'feita' then new.feita_em := coalesce(new.feita_em, now()); end if;
  elsif new.status is distinct from old.status then
    new.status_em := now();
    new.historico := coalesce(old.historico, '[]'::jsonb)
                     || jsonb_build_array(jsonb_build_object('status', new.status, 'em', now(), 'por', auth.uid()));
    if new.status = 'feita' then new.feita_em := now();
    elsif old.status = 'feita' then new.feita_em := null;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists trg_sugestoes_carimbo on public.sugestoes;
create trigger trg_sugestoes_carimbo before insert or update on public.sugestoes
  for each row execute function public.sugestoes_carimbo_status();

-- As que já existem: o começo da história é a data em que foram escritas. Para as que já estão
-- em outro estado, a data da mudança não existe — fica registrado o estado, sem data.
update public.sugestoes
   set status_em = coalesce(status_em, created_at),
       historico = case when status = 'nova'
                        then jsonb_build_array(jsonb_build_object('status','nova','em',created_at))
                        else jsonb_build_array(jsonb_build_object('status','nova','em',created_at),
                                               jsonb_build_object('status',status,'em',null)) end
 where historico = '[]'::jsonb;

-- Conferência depois de rodar:
--   select titulo, status, prioridade, status_em, feita_em, historico from public.sugestoes order by created_at desc;
