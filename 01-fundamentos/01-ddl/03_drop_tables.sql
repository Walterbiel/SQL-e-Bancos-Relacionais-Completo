-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 03_drop_tables.sql
-- TEMA: DDL — DROP, TRUNCATE e boas práticas de remoção
-- OBJETIVO: Entender os comandos de remoção de objetos e quando usar cada um.
-- =============================================================================
-- REGRA DE OURO: em produção, NUNCA execute DROP sem:
--   1. Confirmar que há backup
--   2. Confirmar o ambiente (dev/hml/prod)
--   3. Validar dependências (views, procedures, FKs que referenciam a tabela)
--   4. Comunicar a equipe
-- =============================================================================

-- =============================================================================
-- PARTE 1: DROP TABLE — REMOVE A TABELA E TODOS OS DADOS
-- =============================================================================

-- Sintaxe básica:
-- DROP TABLE [IF EXISTS] nome_tabela [CASCADE | RESTRICT];

-- IF EXISTS: evita erro se a tabela não existir (útil em scripts de CI/CD)
DROP TABLE IF EXISTS public.funcionario_habilidades;

-- RESTRICT (padrão): gera erro se algum objeto depender desta tabela
-- Ex: se uma view usa esta tabela, o DROP falhará com RESTRICT
-- DROP TABLE public.departamentos;  -- falharia pois funcionarios.departamento_id referencia

-- CASCADE: remove automaticamente todos os objetos dependentes
-- (FKs que referenciam, views, indexes, etc.)
-- PERIGO: pode remover mais do que você imagina!
-- DROP TABLE public.departamentos CASCADE;  -- removeria também funcionarios (FK)

-- Verificar dependências ANTES de dropar (pg_depend é o catálogo de dependências)
SELECT
    dep.classid::regclass          AS tipo_objeto_dependente,
    dep.objid::regclass            AS nome_objeto_dependente,
    ref.classid::regclass          AS tipo_objeto_referenciado,
    ref.objid::regclass            AS nome_objeto_referenciado
FROM pg_depend dep
JOIN pg_depend ref ON dep.objid = ref.objid
WHERE ref.objid = 'public.departamentos'::regclass
  AND dep.deptype = 'n';   -- n = dependência normal

-- =============================================================================
-- PARTE 2: DROP MULTIPLE TABLES (remover várias de uma vez)
-- =============================================================================

-- Remove tabelas criadas apenas para exemplo neste módulo
-- (não afeta o schema principal do curso)
DROP TABLE IF EXISTS public.tokens_acesso;
DROP TABLE IF EXISTS public.funcionario_habilidades;
DROP TABLE IF EXISTS public.produtos_preco;

-- Ou em uma única instrução (mais eficiente):
-- DROP TABLE IF EXISTS public.t1, public.t2, public.t3;

-- =============================================================================
-- PARTE 3: TRUNCATE — ESVAZIA A TABELA SEM REMOVER A ESTRUTURA
-- =============================================================================
-- TRUNCATE vs DELETE:
--   TRUNCATE: remove TODOS os dados, muito mais rápido, não pode ter WHERE
--   DELETE:   pode ter WHERE, mais lento, gera logs de WAL, pode ser revertido
--   TRUNCATE: em PostgreSQL pode ser revertido em transação, mas NÃO em MySQL

-- Esvazia tabela de log (mantém a estrutura)
-- RESTART IDENTITY: reseta as sequences (auto-incrementos voltam ao 1)
-- CASCADE: trunca também tabelas que referenciam via FK
TRUNCATE TABLE public.log_pedidos
    RESTART IDENTITY;   -- reseta BIGSERIAL para 1

-- TRUNCATE com CASCADE (cuidado — afeta tabelas filhas)
-- TRUNCATE TABLE public.pedidos RESTART IDENTITY CASCADE;
-- Isso também truncaria itens_pedido e pagamentos (que têm FK para pedidos)

-- =============================================================================
-- PARTE 4: DROP SCHEMA — REMOVE O SCHEMA E TODOS OS SEUS OBJETOS
-- =============================================================================

-- Remove schema somente se estiver vazio
-- DROP SCHEMA IF EXISTS util;

-- Remove schema E todos os objetos dentro dele
-- DROP SCHEMA IF EXISTS util CASCADE;  -- EXTREMAMENTE PERIGOSO EM PRODUÇÃO

-- =============================================================================
-- PARTE 5: DROP INDEX, VIEW, FUNCTION, TRIGGER
-- =============================================================================

-- Remove índice
-- DROP INDEX IF EXISTS public.idx_produtos_categoria;

-- Remove view
-- DROP VIEW IF EXISTS public.vw_pedidos_resumo;

-- Remove function
-- DROP FUNCTION IF EXISTS public.fn_calcular_desconto(NUMERIC, NUMERIC);

-- Remove trigger (necessário informar a tabela)
-- DROP TRIGGER IF EXISTS trg_atualiza_timestamp ON public.funcionarios;

-- =============================================================================
-- PARTE 6: SOFT DELETE — ALTERNATIVA AO DROP/DELETE
-- =============================================================================
-- Em engenharia de dados, raramente deletamos registros fisicamente.
-- Preferimos "soft delete": marcar como inativo, preservando histórico.
-- Isso é crítico para:
--   → Auditoria e conformidade (LGPD, SOX)
--   → Reconstrução de pipelines históricos
--   → Análise de churn e comportamento

-- Exemplo de soft delete: ao invés de DROP/DELETE, marcar como inativo
UPDATE public.clientes
SET
    ativo         = FALSE,
    atualizado_em = NOW()
WHERE cliente_id = 999;   -- cliente fictício

-- View que filtra apenas registros ativos (os consumers só enxergam ativos)
CREATE OR REPLACE VIEW public.vw_clientes_ativos AS
    SELECT * FROM public.clientes WHERE ativo = TRUE;

COMMENT ON VIEW public.vw_clientes_ativos IS
    'Clientes com registro ativo (soft delete oculta os inativos).';

-- =============================================================================
-- PARTE 7: CHECKLIST DE SEGURANÇA ANTES DE DROPAR EM PRODUÇÃO
-- =============================================================================

-- 1. Quais objetos dependem desta tabela?
SELECT
    dependent_ns.nspname  || '.' ||
    dependent_view.relname AS objeto_dependente,
    source_ns.nspname     || '.' ||
    source_table.relname  AS tabela_base
FROM pg_depend
JOIN pg_rewrite        ON pg_depend.objid       = pg_rewrite.oid
JOIN pg_class          dependent_view           ON pg_rewrite.ev_class = dependent_view.oid
JOIN pg_class          source_table             ON pg_depend.refobjid  = source_table.oid
JOIN pg_namespace      dependent_ns             ON dependent_view.relnamespace = dependent_ns.oid
JOIN pg_namespace      source_ns                ON source_table.relnamespace   = source_ns.oid
WHERE source_table.relname = 'clientes'   -- substitua pelo nome da tabela
  AND source_ns.nspname    = 'public'
  AND dependent_view.relname <> source_table.relname
ORDER BY objeto_dependente;

-- 2. Qual o tamanho da tabela? (para estimar impacto)
SELECT
    schemaname,
    relname                                       AS tabela,
    pg_size_pretty(pg_total_relation_size(relid)) AS tamanho_total,
    n_live_tup                                    AS linhas_aprox
FROM pg_stat_user_tables
WHERE schemaname = 'public'
ORDER BY pg_total_relation_size(relid) DESC;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ DROP TABLE com IF EXISTS, CASCADE e RESTRICT
-- ✓ Como verificar dependências antes de dropar
-- ✓ TRUNCATE vs DELETE (diferenças críticas)
-- ✓ RESTART IDENTITY para resetar sequences
-- ✓ DROP de outros objetos: schema, index, view, function, trigger
-- ✓ Soft delete como alternativa segura ao delete físico
-- ✓ Checklist de segurança para ambientes de produção
-- =============================================================================
-- Próximo módulo: 02-dml/ — INSERT, UPDATE, DELETE, MERGE
-- =============================================================================
