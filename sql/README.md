# Migrações SQL — LPS Tripoloni

Rodar em ordem, uma vez cada, no SQL Editor do Supabase (projeto `vmseakjzavkqrkdqtzzp`). Todas são idempotentes (podem rodar de novo sem quebrar).

| Arquivo | O que faz | Status |
|---|---|---|
| `01_schema_supabase_proprio.sql` | Schema completo inicial (obras, servicos, lotes, RLS, etc.) | ✅ já rodado |
| `02_fix_obras_rls.sql` | Corrige a policy de INSERT de `obras` (bug do 403 ovo-e-galinha) | ✅ já rodado |
| `03_add_ajustes_manuais.sql` | Coluna `obras.ajustes_manuais` (ajuste manual do cronograma) | ✅ já rodado |
| `04_add_contrato_obra.sql` | Colunas `obras.cliente`, `valor_contrato`, `aditivos` | ⚠️ confirmar se já rodou |
| `05_add_histograma.sql` | Tabelas `recursos` e `apontamento_recursos` (aba Histograma) | ⚠️ confirmar se já rodou |
| `06_add_categoria_recurso.sql` | Coluna `recursos.categoria` (agrupamento na tabela Realizado) | ✅ já rodado |
| `07_add_cenarios.sql` | Colunas novas em `cenarios` (tabela já existia desde o `01`; agora com tipo/revisao/ativo/ajustes_manuais/ordem) | ⚠️ corrigido — rodar de novo |
| `08_add_producao_diaria.sql` | Confirma colunas usadas em `producao_diaria` (tabela já existia desde o `01`) | ⚠️ rodar (seguro repetir) |
| `09_add_pacote_contratual_lote.sql` | Coluna `lotes.pacote_contratual` (obra com vários contratos/lotes, cronograma integrado mas relatório separado) | ⚠️ novo — rodar |
| `10_add_estacas.sql` | Estaqueamento por lote (`lote_estacas`, `estaca_quantidades`, `estaca_apontamentos`) — controle de produção por estaca (corte/aterro/CFT/base…), sem mexer no cronograma | ⚠️ novo — rodar |
| `11_add_apoio_administrativo.sql` | Tabela `apoio_admin` — catálogo de mão de obra/recursos indiretos em 3 níveis (Apoio Administrativo) | ⚠️ novo — rodar |
| `12_add_apoio_alocacao.sql` | Tabela `apoio_alocacao` (quantidade + período por item) | ❌ substituída pela 13 — não precisa rodar |
| `13_add_apoio_config.sql` | Coluna `apoio_admin.config` — composição de funções/equipamentos por item (igual à equipe típica de serviço) | ⚠️ novo — rodar |
| `14_add_acessos.sql` | Acessos por obra: perfis planejador/gestor/visualizador, abas permitidas por membro (`obra_membros.permissoes`), convite por e-mail (`obra_convites` + `convidar_membro()` + trigger em `auth.users`), e RLS que só deixa planejador/gestor escrever. **Quem já era membro continua com acesso** (criador vira planejador; demais viram gestor com todas as abas). | ⚠️ novo — rodar **antes** de usar a tela Acessos |
| `15_add_recurso_aliases.sql` | Coluna `recursos.aliases` — de-para de nomes pra importar o realizado do histograma das abas "Dados EFETIVO DP" / "DADOS Realizado CEQ" da planilha de acompanhamento | ⚠️ novo — rodar antes de usar "Importar DP + CEQ" |
| `16_add_recurso_classe.sql` | Coluna `recursos.classe` — classificação da mão de obra (MOD direta / MOI indireta), usada no filtro do histograma e preenchida sozinha pela importação DP + CEQ | ⚠️ novo — rodar pra usar o filtro MOD/MOI |
| `17_add_admin_desenvolvedor.sql` | Registra a sua conta como **desenvolvedor (admin global)**: enxerga e edita todas as obras, inclusive as criadas por outras pessoas. Troque o e-mail no topo do arquivo antes de rodar. | ⚠️ novo — rodar com o seu e-mail |
| `18_limita_criacao_de_obras.sql` | Só desenvolvedor (ilimitado) e planejador (uma obra do zero) podem criar obra; gestor e visualizador não criam | ⚠️ novo — rodar depois da 17 |
| `19_add_realizado_terceiro.sql` | Coluna `apontamento_recursos.quantidade_terceiro` — parcela de terceiros dentro do realizado (total = próprio + terceiro); preenchida pela coluna Locador na importação CEQ | ⚠️ novo — rodar pra separar próprio × terceiro |
| `20_add_linha_balanco.sql` | Coluna `obras.linha_balanco` — estudo de linha de balanço (lotes, atividades, início, duração e ritmo), independente do Tempo-Caminho | ⚠️ novo — rodar pra usar a tela Linha de Balanço |
| `21_add_perfil_controle.sql` | Novo perfil **Controle** (edita só nas abas liberadas, igual ao gestor) nos membros, convites e na RLS | ⚠️ novo — rodar pra usar o perfil Controle |
| `22_add_presenca.sql` | Tabela `presenca` — mostra quem está usando o app agora (obra e tela), com sinal de vida a cada minuto | ⚠️ novo — rodar pra ver quem está online |
| `23_add_auditoria.sql` | Tabela `auditoria` + triggers nas tabelas da obra — registra quem alterou o quê e quando (antes/depois), lido em Cadastro → Histórico de alterações | ⚠️ novo — rodar pra ter o histórico |
| `24_programacao_semanal.sql` | Campos novos nos `compromissos` (grupo, etapa, lote final, detalhamento, origem, ordem) — Programação Semanal com sugestões do Tempo-Caminho e da Linha de Balanço | ⚠️ novo — rodar pra usar a Programação Semanal |
| `25_fix_views_security_invoker.sql` | Põe `security_invoker` nas views `vw_ppc_semanal` e `vw_curva_s` — sem isso elas ignoravam a RLS e mostravam dados de todas as obras (aviso crítico do Advisor) | ⚠️ novo — rodar pra fechar a falha |
| `26_restricoes_acompanhamento.sql` | Restrições com código (R-001), prazo original, data de conclusão, histórico de revisões e status `cancelada` — base do acompanhamento e do dashboard de IRR/TMD/TMR | ⚠️ novo — rodar pra usar o Médio Prazo |
| `27_restricoes_pacote_local.sql` | Campos livres `pacote` e `local` nas restrições — o que a planilha da obra já traz e não cabia em serviço/lote | ⚠️ novo — rodar pra importar a planilha de restrições |
| `28_restricoes_data_impacto.sql` | Separa `data_impacto` (quando atrapalha a obra, base do prazo e do IRR) da `data_prazo` (previsão de remoção, revisável) | ⚠️ novo — rodar junto com a 26 e a 27 |
| `29_estacas_geometria.sql` | Largura, volumes de projeto e espessura por estaca, "não se aplica" e código/EAP do serviço — base da importação do controle de produção | ⚠️ novo — rodar pra importar os informes de produção |
| `30_estaca_volume_projeto.sql` | `volume_projeto` na estaca — o escopo da obra toda, separado da `quantidade` que é o saldo planejado | ⚠️ novo — rodar junto com a 29 |
| `31_estaca_volume_realizado.sql` | `volume_realizado` por estaca — o avanço volumétrico, que não sai das datas (uma estaca pode estar 95% cortada) | ⚠️ novo — rodar junto com a 29 e a 30 |
| `32_orcamento_ava.sql` | Coluna `obras.orcamento` — orçamento do projeto importado da planilha de composições e os lançamentos da AVA (valor agregado) | ⚠️ novo — rodar pra usar Cadastro → Orçamento e Acompanhamento → AVA |
| `33_eap_servicos.sql` | Coluna `obras.eap` — EAP de serviços e o de-para entre código de controle, código contratual, serviço do Tempo-Caminho e item do orçamento | ⚠️ novo — rodar pra usar Cadastro → EAP de serviços |
| `34_cadastro_so_por_convite.sql` | Criar conta só com o e-mail convidado — a trava fica no banco (trigger em `auth.users`), então vale também pra quem chamar a API direto | ⚠️ novo — rodar pra fechar o cadastro aberto |
| `35_add_historico_obra.sql` | Coluna `obras.historico` — o que a obra já tinha executado ANTES do plano desta plataforma (contrato e executado por serviço, com data de corte); sem ela as curvas medem o avanço contra o saldo, como se a obra começasse do zero na semana 1 | ⚠️ novo — rodar pra importar o histórico da obra |

| `36_equipe_macro.sql` | Coluna `obras.equipe_macro` — equipe típica dimensionada por macro-grupo (Duplicação, Restauração, OAE, Serviços diversos): a equipe responde por todos os serviços do grupo e permanece do início do primeiro ao fim do último | ⚠️ novo — rodar pra dimensionar equipe por macro-grupo |
| `43_travas_edicao.sql` | Tabela `edicao_travas` + funções `trava_pegar`/`trava_soltar` — trava de edição por tela: quem abre uma tela de edição da obra fica com ela, quem chega depois entra em modo de visualização; cai sozinha 2 min depois de sair ou 15 min sem mexer; planejador/desenvolvedor podem assumir | ⚠️ novo — rodar pra ligar a trava de edição |
| `44_sugestoes_gestao.sql` | Colunas `prioridade`, `categoria`, `versao`, `status_em`, `feita_em` e `historico` em `sugestoes` + gatilho que carimba cada mudança de estado — é o que alimenta os indicadores da aba Sugestões do painel gerencial (tempo até a primeira resposta, tempo até implementar, feitas por mês) | ⚠️ novo — rodar pra ligar os indicadores de sugestões |
| `53_backups_automaticos.sql` | Tabela `backups` + funções `backup_gerar`/`backup_exportar` + agendamento no pg_cron — retrato completo de cada obra às 03h, 09h, 15h e 21h (só quando mudou; 30 dias de automáticos, 90 de manuais) e o botão "🛡 Backup" da faixa superior. Restaurar: `RESTAURAR_cenario_ou_obra.sql` | ⚠️ novo — rodar pra ligar o backup |

Pra saber **o que já rodou neste banco**, cole `CHECK_migracoes.sql` no SQL Editor do Supabase: ele lista cada migração com rodou/falta, sem alterar nada.

Novos arquivos de migração devem ser salvos aqui (não em Downloads), numerados em sequência.
