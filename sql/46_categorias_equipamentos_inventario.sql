-- 46 — Categoria dos equipamentos das obras = CATEGORIA do inventário de equipamentos
--
-- Por quê: cada obra cadastrou a categoria (o "grupo") dos equipamentos do seu jeito —
-- "MAQUINAS PESADAS", "MAQUINA PESADA - ROLOS", "CARGA SEMI-REBOQUE", "USINA/BRITAGEM",
-- "VEÍCULOS"… — e o painel gerencial mostrava o mesmo tipo de equipamento em grupos
-- diferentes, que não batiam com o inventário. A base passa a ser uma só: as categorias da
-- planilha de inventário da empresa.
--
-- O que faz, só em recursos do tipo equipamento (funções não são tocadas):
--   1. guarda a categoria de antes de cada equipamento em public.bkp_recursos_categoria_46;
--   2. troca os nomes antigos de categoria pelo equivalente do inventário (tabela _ren);
--      "USINA/BRITAGEM" vai para a usina certa pelo nome do equipamento, ou BRITAGEM;
--   3. acerta a grafia de quem já usa uma categoria do inventário escrita de outro jeito
--      (acento, maiúscula);
--   4. por último, e valendo mais que os passos anteriores: equipamento cujo nome começa com o
--      código da família ("ES - ESCAVADEIRA…"), e cujo nome bate com o da família, recebe a
--      categoria dessa família no inventário.
--
-- No fim, a consulta de conferência lista o que ainda ficou fora da lista (categoria que não
-- deu para deduzir) — esses se acertam no painel gerencial, em "⚙ Padronizar obras".
--
-- Desfazer:
--   update public.recursos r set categoria=b.categoria from public.bkp_recursos_categoria_46 b where b.id=r.id;
--
-- Rodar no SQL Editor do Supabase. Pode rodar mais de uma vez (o backup guarda só a 1ª vez).

begin;

create table if not exists public.bkp_recursos_categoria_46 as
  select id, obra_id, nome, categoria, now() as em from public.recursos where tipo='equipamento';
alter table public.bkp_recursos_categoria_46 enable row level security;   -- sem política: ninguém lê pela API

create temp table _fam(cod text primary key, cat text, nome text) on commit drop;   -- família do inventário: código, categoria, nome
insert into _fam(cod,cat,nome) values
  ('AA','IMPLEMENTOS','ARADO AIVECA'),
  ('AC','BRITAGEM','AERO CLASSIFICADOR'),
  ('AP','IMPLEMENTOS','ARRUADOR PNEUMATICO'),
  ('AV','BRITAGEM','ALIMENTADOR VIBRATORIO'),
  ('BCR','EQUIPAMENTOS LEVES','BOMBA DE CONCRETO REBOCADOR'),
  ('BI','BRITAGEM','BRITADOR DE IMPACTO'),
  ('BLA','IMPLEMENTOS','BOMBA DE LAVAR AUTOS'),
  ('BLS','IMPLEMENTOS','BALSA MULTICASCO'),
  ('BM','BRITAGEM','BRITADOR DE MANDIBULAS'),
  ('BMM','BRITAGEM','BRITADOR MOVEL DE MANDIBULAS'),
  ('BOD','EQUIPAMENTOS LEVES','BOMBA D''AGUA'),
  ('BPC','IMPLEMENTOS','BOMBA PROJETORA DE CONCRETO'),
  ('BR','BALANCAS','BALANCA RODOVIARIA'),
  ('BRM','BRITAGEM','BRITAGEM MOVEL'),
  ('BT','IMPLEMENTOS','BETONEIRA'),
  ('CA','EQUIPAMENTOS LEVES','COMPRESSOR DE AR'),
  ('CAC','CAMINHAO','CAMINHAO APLICADOR DE CURA'),
  ('CAE','IMPLEMENTOS','COMPRESSOR DE AR ESTACIONARIO'),
  ('CB','CAMINHAO','CAMINHAO BASCULANTE'),
  ('CBC','CAMINHAO','CAMINHAO BOMBEAR CONCRETO'),
  ('CBCI','IMPLEMENTOS',''),
  ('CBM','CAMINHAO','CAMINHAO BASCULANTE MINERIO'),
  ('CBP','CAMINHAO','CAMINHAO BASCULANTE PASSAGEIRO'),
  ('CBR','CAMINHAO','CAMINHAO BASCULANTE ROLL ON ROLL O'),
  ('CC','CAMINHAO','CAMINHAO CONCRETO'),
  ('CEC','CAMINHAO','CAMINHAO ESPARGIDOR DE CIMENTO'),
  ('CES','IMPLEMENTOS','COMPACTADOR ESTAQUEADOR DE SOLO'),
  ('CF','CAMINHAO','CAMINHAO FIXO'),
  ('CFM','CAMINHAO','CAMINHAO FIXO MUNK'),
  ('CFP','CAMINHAO','CAMINHAO FIXO PASSAGEIRO'),
  ('CFV','CAMINHAO','CAMINHAO FIXO VIGA'),
  ('CHS','CAMINHAO','CAMINHAO HIDROSEMEADURA'),
  ('CL','CAMINHAO','CAMINHAO COMBOIO'),
  ('CM','CAMINHAO','CAVALO MECANICO'),
  ('CME','CONTAINER','CONTAINER MARITIMO EXPORTACAO'),
  ('CML','CONTAINER','CONTEINER METALICO LUBRIFICACAO'),
  ('CP','CAMINHAO','CAMINHAO PIPA'),
  ('CR','IMPLEMENTOS','ROLO DE GRELHA'),
  ('CSMP','BRITAGEM','CONJUNTO SEMIMOVEL DE PENEIRAS'),
  ('CTA','IMPLEMENTOS','CARRETA TANQUE AGRICOLA'),
  ('CV','BRITAGEM','CALHA VIBRATORIA'),
  ('EA','IMPLEMENTOS','ESPALHADOR DE AGREGADOS'),
  ('EP','MAQUINA PESADA','EMPILHADEIRA'),
  ('ER','IMPLEMENTOS','ENXADA ROTATIVA'),
  ('ES','MAQUINA PESADA','ESCAVADEIRA HIDRAULICA'),
  ('ETR','TOPOGRAFIA','ESTACAO TOTAL ROBOTICA'),
  ('FRS','MAQUINA PESADA','FRESADORA ESCAV ELEVADORA FRIO'),
  ('GD','IMPLEMENTOS','GRADE DE DISCO'),
  ('GG','GERADOR','GRUPO GERADOR'),
  ('GGPP','GERADOR','GRUPO GERADO PEQUENO PORTE'),
  ('GHM','MAQUINA PESADA','GUINDASTE HIDRAULICO MOVEL'),
  ('GSD','IMPLEMENTOS','GRUPO DE SOLDA A DIESEL'),
  ('MAQUINA DE SERRA FITA HIDRAULICA','MAQUINA DE CORTE',''),
  ('MC','MAQUINA PESADA','MINI CARREGADEIRA'),
  ('MCC','EQUIPAMENTOS LEVES','MAQUINA DE CONCRETAR CANALETA'),
  ('MCP','EQUIPAMENTOS LEVES','MAQUINA CORTAR PAVIMENTO'),
  ('MDA','MAQUINA PESADA','MULTI DISTRIBUIDOR DE AGREGADOS'),
  ('MDAB','MAQUINA PESADA','MULTIDISTRIBUIDOR AGREGADOS BARRA'),
  ('MES','MAQUINA PESADA','MINI ESCAVADEIRA'),
  ('MLA','IMPLEMENTOS','MAQUINA DE LAVAR AUTOS'),
  ('MMF','EQUIPAMENTOS LEVES','MAQUINA DE MEIO FIO'),
  ('MN','MAQUINA PESADA','MOTONIVELADORA'),
  ('MRH','IMPLEMENTOS','MARTELO ROMPEDOR HIDRAULICO'),
  ('MSR','IMPLEMENTOS','MICRO SEMI REBOQUE'),
  ('MTP','EQUIPAMENTOS LEVES','MICRO TRATOR DE PNEU'),
  ('MV','BRITAGEM','MESA VIBRATORIA'),
  ('PA','CAMINHAO','PIPA ASFALTICO'),
  ('PAV','MAQUINA PESADA','PAVIMENTADORA DE CONCRETO'),
  ('PC','MAQUINA PESADA','PA CARREGADEIRA'),
  ('PH','IMPLEMENTOS','PERFURATRIZ HIDRAULICA'),
  ('PR','BRITAGEM','CARRETA DE PERFURACAO DE ROCHA'),
  ('PV','BRITAGEM','PENEIRA VIBRATORIA'),
  ('RB','EQUIPAMENTOS LEVES','REBOCADOR'),
  ('RC','BRITAGEM','REBRITADOR DE CONE'),
  ('REC','MAQUINA PESADA','RECICLADORA'),
  ('RES','MAQUINA PESADA','RETRO ESCAVADEIRA'),
  ('RH','MAQUINA PESADA','ROLO HYSTER'),
  ('RHA','IMPLEMENTOS','ROCADEIRA HIDRAULICA ARTICULADA'),
  ('RM','BRITAGEM','REBRITADOR DE MANDIBULAS'),
  ('RP','MAQUINA PESADA','ROLO DE PNEUS'),
  ('RR','IMPLEMENTOS','ROCADEIRA REBOCAVEL P/CAMPO'),
  ('RT','MAQUINA PESADA','ROLO COMPACTADOR TAMPING'),
  ('RTD','MAQUINA PESADA','ROLO COMPACTADOR TANDEM'),
  ('RV','MAQUINA PESADA','ROLO COMPACTADOR VIBRATORIO'),
  ('SC','USINA DE CONCRETO','SILO DE CIMENTO'),
  ('SR','IMPLEMENTO RODOVIARIO','SEMI REBOQUE'),
  ('SRB','IMPLEMENTOS','SEMI REBOQUE SANITARIO'),
  ('SRD','IMPLEMENTO RODOVIARIO','SEMI REBOQUE DOLLY'),
  ('TA','CAMINHAO','CAMINHAO TANQUE ABASTECEDOR DE COMB'),
  ('TD','IMPLEMENTOS','TANQUE DE DIESEL'),
  ('TE','MAQUINA PESADA','TRATOR DE ESTEIRA'),
  ('TIL','EQUIPAMENTO MOVEL','TORRE DE ILUMINACAO'),
  ('TL','IMPLEMENTOS','TRELICA LANCADEIRA'),
  ('TMF','IMPLEMENTOS','TAMBOR DE MICROFRESAGEM'),
  ('TP','MAQUINA PESADA','TRATOR DE PNEUS'),
  ('TPA','IMPLEMENTOS','TANQUE DE PRODUTO ASFALTICO'),
  ('TTV','IMPLEMENTOS','TANQUE TERMICO VERTICAL'),
  ('UA','USINA DE ASFALTO','USINA DE ASFALTO'),
  ('UBR','BRITAGEM','USINA BENEFICIAMENTO RAP'),
  ('UC','USINA DE CONCRETO','USINA DE CONCRETO'),
  ('UMP','USINA DE ASFALTO','USINA DE MICROPAVIMENTO'),
  ('UMPB','USINA DE ASFALTO','USINA DE MICROPAVIMENTO BARRA'),
  ('US','USINA DE SOLOS','USINA DE SOLO'),
  ('USINA DE CONCRETO MOVEL','USINA DE CONCRETO',''),
  ('VA','MAQUINA PESADA','VIBRO ACABADORA'),
  ('VAF','VEICULOS LEVES','VEICULO AUTO FOSSA'),
  ('VASSOURA RECOLHEDORA BOB CAT','IMPLEMENTOS',''),
  ('VM','IMPLEMENTOS','VASSOURA MECANICA'),
  ('VP','VEICULOS LEVES','VEICULO DE PASSEIO'),
  ('VTP','CAMINHAO','VEICULO DE TRANPORTE DE PASSAGEIRO');

create temp table _ren(de text primary key, para text) on commit drop;
insert into _ren(de,para) values
  ('CARGA SEMI-REBOQUE','IMPLEMENTO RODOVIARIO'),
  ('CARGA SEMI REBOQUE','IMPLEMENTO RODOVIARIO'),
  ('SEMI-REBOQUE','IMPLEMENTO RODOVIARIO'),
  ('CARRETAS','IMPLEMENTO RODOVIARIO'),
  ('CARRETA','IMPLEMENTO RODOVIARIO'),
  ('IMPLEMENTOS RODOVIARIOS','IMPLEMENTO RODOVIARIO'),
  ('EQUIPAMENTOS MOVEIS','EQUIPAMENTO MOVEL'),
  ('EQUIPAMENTOS MOVEL','EQUIPAMENTO MOVEL'),
  ('MAQUINAS PESADAS','MAQUINA PESADA'),
  ('MAQUINA PESADA - ROLOS','MAQUINA PESADA'),
  ('MAQUINA PESADA - TRATORES','MAQUINA PESADA'),
  ('MAQUINAS PESADAS - ROLOS','MAQUINA PESADA'),
  ('MAQUINAS PESADAS - TRATORES','MAQUINA PESADA'),
  ('PESADOS','MAQUINA PESADA'),
  ('EQUIPAMENTOS PESADOS','MAQUINA PESADA'),
  ('VEICULOS','VEICULOS LEVES'),
  ('VEICULO','VEICULOS LEVES'),
  ('VEICULOS PEQUENOS','VEICULOS LEVES'),
  ('VEICULO LEVE','VEICULOS LEVES'),
  ('CAMINHOES','CAMINHAO'),
  ('EQUIPAMENTO LEVE','EQUIPAMENTOS LEVES'),
  ('IMPLEMENTO','IMPLEMENTOS'),
  ('BALANCA','BALANCAS'),
  ('GERADORES','GERADOR'),
  ('USINAS DE ASFALTO','USINA DE ASFALTO'),
  ('USINAS DE CONCRETO','USINA DE CONCRETO');

create temp table _val(cat text primary key) on commit drop;
insert into _val(cat) values
  ('BALANCAS'),
  ('BRITAGEM'),
  ('CAMINHAO'),
  ('CONTAINER'),
  ('EQUIPAMENTO MOVEL'),
  ('EQUIPAMENTOS LEVES'),
  ('GERADOR'),
  ('IMPLEMENTO RODOVIARIO'),
  ('IMPLEMENTOS'),
  ('MAQUINA DE CORTE'),
  ('MAQUINA PESADA'),
  ('TOPOGRAFIA'),
  ('USINA DE ASFALTO'),
  ('USINA DE CONCRETO'),
  ('USINA DE SOLOS'),
  ('VEICULOS LEVES');

-- texto comparável: maiúsculo, sem acento, espaços simples
create or replace function pg_temp.n(t text) returns text language sql immutable as $$
  select btrim(regexp_replace(translate(upper(coalesce(t,'')),'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ','AAAAAEEEEIIIIOOOOOUUUUC'),'\s+',' ','g'))
$$;
-- 1ª palavra, sem o plural: "ROLOS COMPACTADORES" → "ROLO"
create or replace function pg_temp.p1(t text) returns text language sql immutable as $$
  select case when length(w)>3 and right(w,1)='S' then left(w,-1) else w end from (select split_part(pg_temp.n(t),' ',1) as w) x
$$;

-- 2. nomes antigos
update public.recursos r set categoria=x.para
  from _ren x
 where r.tipo='equipamento' and pg_temp.n(r.categoria)=x.de;

update public.recursos r set categoria=case
    when pg_temp.n(r.nome) ~ 'ASFALT' then 'USINA DE ASFALTO'
    when pg_temp.n(r.nome) ~ 'CONCRET|SILO' then 'USINA DE CONCRETO'
    when pg_temp.n(r.nome) ~ 'SOLO' then 'USINA DE SOLOS'
    else 'BRITAGEM' end
 where r.tipo='equipamento' and pg_temp.n(r.categoria) in ('USINA/BRITAGEM','USINAS/BRITAGEM','USINA / BRITAGEM','USINAS');

-- 3. grafia
update public.recursos r set categoria=v.cat
  from _val v
 where r.tipo='equipamento' and pg_temp.n(r.categoria)=v.cat and r.categoria<>v.cat;

-- 4. código da família no começo do nome — e a 1ª palavra do nome batendo com a da família,
--    porque há código repetido com outro significado ("CM - CARRETA" × família CM = CAVALO
--    MECANICO; "CP - CARRETA PRANCHA" × CP = CAMINHAO PIPA)
update public.recursos r set categoria=f.cat
  from _fam f
 where r.tipo='equipamento'
   and upper(substring(r.nome from '^\s*([A-Za-z0-9]{1,6})\s+-\s+'))=f.cod
   and (coalesce(f.nome,'')='' or pg_temp.p1(regexp_replace(r.nome,'^\s*[A-Za-z0-9]{1,6}\s+-\s+',''))=pg_temp.p1(f.nome))
   and r.categoria is distinct from f.cat;

commit;

-- Conferência: categorias de equipamento em uso, e quantos estão fora da lista do inventário
select r.categoria, count(*) as equipamentos, count(distinct r.obra_id) as obras,
       coalesce(r.categoria = any(array['BALANCAS','BRITAGEM','CAMINHAO','CONTAINER','EQUIPAMENTO MOVEL','EQUIPAMENTOS LEVES','GERADOR','IMPLEMENTO RODOVIARIO','IMPLEMENTOS','MAQUINA DE CORTE','MAQUINA PESADA','TOPOGRAFIA','USINA DE ASFALTO','USINA DE CONCRETO','USINA DE SOLOS','VEICULOS LEVES']),false) as do_inventario,
       string_agg(distinct r.nome, ' | ') filter (where r.categoria is null or r.categoria <> all(array['BALANCAS','BRITAGEM','CAMINHAO','CONTAINER','EQUIPAMENTO MOVEL','EQUIPAMENTOS LEVES','GERADOR','IMPLEMENTO RODOVIARIO','IMPLEMENTOS','MAQUINA DE CORTE','MAQUINA PESADA','TOPOGRAFIA','USINA DE ASFALTO','USINA DE CONCRETO','USINA DE SOLOS','VEICULOS LEVES'])) as exemplos_fora
  from public.recursos r
 where r.tipo='equipamento'
 group by r.categoria
 order by do_inventario, r.categoria;
