-- =============================================================================
-- MÓDULO 04 — PERFORMANCE
-- ARQUIVO: 01_indices.sql
-- TEMA: Índices — Tipos, criação e estratégias de uso
-- =============================================================================
-- ÍNDICE = estrutura auxiliar que acelera a busca de dados.
-- Trade-off: acelera SELECT mas desacelera INSERT/UPDATE/DELETE.
-- Use índices onde há filtros frequentes, JOINs e ORDER BY.
-- NÃO crie índices em colunas com baixa seletividade (poucos valores distintos).
-- =============================================================================

-- =============================================================================
-- PARTE 1: B-TREE INDEX (padrão — mais comum)
-- =============================================================================
-- Estrutura em árvore balanceada. Bom para:
--   = , <, >, BETWEEN, ORDER BY, LIKE 'prefixo%'

-- Índice simples em coluna de alta seletividade
CREATE INDEX IF NOT EXISTS idx_clientes_email
    ON public.clientes(email);
-- Útil para: WHERE email = '...', LOGIN por email

-- Índice em coluna de data (filtros temporais são muito comuns)
CREATE INDEX IF NOT EXISTS idx_pedidos_data_pedido
    ON public.pedidos(data_pedido DESC);  -- DESC = otimizado para ORDER BY DESC
-- Útil para: WHERE data_pedido BETWEEN ..., ORDER BY data_pedido DESC

-- ÍNDICE COMPOSTO (múltiplas colunas)
-- A ORDEM DAS COLUNAS IMPORTA:
--   → Coluna mais seletiva primeiro
--   → Coluna mais usada em filtros primeiro
--   → Coluna usada em ORDER BY por último
CREATE INDEX IF NOT EXISTS idx_pedidos_cliente_data
    ON public.pedidos(cliente_id, data_pedido DESC);
-- Útil para: WHERE cliente_id = X ORDER BY data_pedido DESC
-- Inútil para: WHERE data_pedido = X (sem o cliente_id na esquerda)

-- Índice composto em produtos para queries comuns
CREATE INDEX IF NOT EXISTS idx_produtos_cat_ativo_preco
    ON public.produtos(categoria_id, ativo, preco_venda);
-- Útil para: WHERE categoria_id = X AND ativo = TRUE ORDER BY preco_venda

-- =============================================================================
-- PARTE 2: UNIQUE INDEX
-- =============================================================================

-- Índice único garante unicidade E acelera buscas
CREATE UNIQUE INDEX IF NOT EXISTS idx_clientes_cpf_unico
    ON public.clientes(cpf)
    WHERE cpf IS NOT NULL;   -- índice parcial: ignora NULLs (permite múltiplos NULLs)

-- =============================================================================
-- PARTE 3: PARTIAL INDEX (índice parcial)
-- =============================================================================
-- Indexa apenas um SUBCONJUNTO das linhas.
-- Menor, mais rápido e mais eficiente que índice completo quando o filtro é seletivo.

-- Só indexa pedidos não concluídos (que mais precisam de acesso rápido)
CREATE INDEX IF NOT EXISTS idx_pedidos_pendentes
    ON public.pedidos(status_id, data_pedido)
    WHERE status_id IN (1, 2, 3);   -- aguardando_pagamento, pago, em_separacao
-- Pedidos entregues/cancelados raramente precisam de busca rápida

-- Só indexa produtos ativos com estoque (mais consultados)
CREATE INDEX IF NOT EXISTS idx_produtos_ativos_com_estoque
    ON public.produtos(categoria_id, preco_venda)
    WHERE ativo = TRUE AND estoque_atual > 0;

-- =============================================================================
-- PARTE 4: COVERING INDEX (índice cobridor — com INCLUDE)
-- =============================================================================
-- INCLUDE: adiciona colunas ao índice SEM indexá-las.
-- Permite satisfazer a query APENAS com o índice (sem acessar a tabela principal).
-- Isso é chamado de "Index-Only Scan" — muito mais rápido.

CREATE INDEX IF NOT EXISTS idx_pedidos_cobridor
    ON public.pedidos(cliente_id, data_pedido)
    INCLUDE (valor_total, status_id);   -- inclui essas colunas para index-only scan
-- SELECT valor_total, status_id FROM pedidos WHERE cliente_id = X ORDER BY data_pedido
-- → NÃO precisa ir à tabela! Tudo está no índice.

-- =============================================================================
-- PARTE 5: EXPRESSION INDEX (índice em expressão)
-- =============================================================================
-- Indexa o RESULTADO de uma expressão, não a coluna diretamente.
-- Essencial quando queries filtram por expressões transformadas.

-- Busca insensível a maiúsculas/minúsculas por email
CREATE INDEX IF NOT EXISTS idx_clientes_email_lower
    ON public.clientes(LOWER(email));
-- Agora esta query usa o índice:
-- WHERE LOWER(email) = 'joao@email.com'  ← SEM o índice seria seq scan

-- Extrai ano/mês para filtros por período
CREATE INDEX IF NOT EXISTS idx_pedidos_ano_mes
    ON public.pedidos(DATE_TRUNC('month', data_pedido));
-- WHERE DATE_TRUNC('month', data_pedido) = '2024-01-01'  ← usa o índice

-- =============================================================================
-- PARTE 6: GIN INDEX — para arrays, JSONB e full-text search
-- =============================================================================
-- GIN (Generalized Inverted Index): ideal para colunas com múltiplos valores
-- (arrays, JSONB, tsvector para busca de texto).

-- Exemplo com JSONB (se tivermos metadados em JSON)
ALTER TABLE public.produtos ADD COLUMN IF NOT EXISTS metadados JSONB;

-- GIN no JSONB (acelera @>, ?, ?|, ?& — operadores de containment)
CREATE INDEX IF NOT EXISTS idx_produtos_metadados_gin
    ON public.produtos USING GIN (metadados);
-- WHERE metadados @> '{"cor": "preto"}'   ← usa GIN

-- GIN em arrays
CREATE INDEX IF NOT EXISTS idx_regioes_ufs_gin
    ON public.regioes USING GIN (uf_siglas);
-- WHERE 'SP' = ANY(uf_siglas)   ← usa GIN

-- Full-text search com GIN
ALTER TABLE public.produtos ADD COLUMN IF NOT EXISTS busca_texto TSVECTOR;

-- Atualiza o vetor de busca (combina nome + descrição)
UPDATE public.produtos
SET busca_texto = TO_TSVECTOR('portuguese', COALESCE(nome, '') || ' ' || COALESCE(descricao, ''));

CREATE INDEX IF NOT EXISTS idx_produtos_fts
    ON public.produtos USING GIN (busca_texto);

-- Busca por texto completo:
SELECT produto_id, nome
FROM   public.produtos
WHERE  busca_texto @@ TO_TSQUERY('portuguese', 'notebook & profissional');

-- =============================================================================
-- PARTE 7: BRIN INDEX — para colunas com correlação física (dados ordenados)
-- =============================================================================
-- BRIN (Block Range Index): índice muito pequeno para tabelas GRANDES.
-- Funciona bem quando os dados fisicamente estão ordenados (ex: data de inserção).
-- Muito menor que B-tree, mas menos preciso (pode retornar falsos positivos).

-- Ideal para tabelas de log/evento onde os dados chegam ordenados por data
CREATE INDEX IF NOT EXISTS idx_log_pedidos_brin
    ON public.log_pedidos USING BRIN (alterado_em);
-- Para tabelas de bilhões de linhas, BRIN é muito mais econômico que B-tree.

-- =============================================================================
-- PARTE 8: ESTRATÉGIAS DE ÍNDICES — QUANDO CRIAR E QUANDO NÃO CRIAR
-- =============================================================================

/*
CRIE ÍNDICES QUANDO:
  ✓ A coluna aparece frequentemente em WHERE, JOIN ON, ORDER BY
  ✓ A coluna tem alta seletividade (muitos valores distintos)
  ✓ A tabela tem mais de ~10.000 linhas
  ✓ A query é executada muitas vezes (alta frequência)
  ✓ A coluna é FK (chave estrangeira) — sempre indexe FKs!

NÃO CRIE ÍNDICES QUANDO:
  ✗ A coluna tem baixa seletividade (ex: boolean, status com 3 opções)
  ✗ A tabela é pequena (< 1.000 linhas — seq scan pode ser mais rápido)
  ✗ A coluna é raramente usada em filtros
  ✗ A tabela tem muito mais INSERT/UPDATE do que SELECT
  ✗ Já existe um índice composto que começa pela mesma coluna

REGRA DE OURO:
  → Índice em FK é SEMPRE necessário para evitar seq scan em JOINs
  → Partial index quando só uma fração das linhas é consultada
  → Covering index quando a query acessa pouquíssimas colunas
  → Expression index quando usa funções no WHERE
*/

-- =============================================================================
-- PARTE 9: MANUTENÇÃO DE ÍNDICES
-- =============================================================================

-- Lista todos os índices com tamanho e uso
SELECT
    schemaname,
    tablename       AS tabela,
    indexname       AS indice,
    idx_scan        AS vezes_usado,
    idx_tup_read    AS linhas_lidas_via_indice,
    pg_size_pretty(pg_relation_size(indexrelid)) AS tamanho
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
ORDER BY idx_scan DESC;

-- Índices nunca usados (candidatos a remoção)
SELECT
    schemaname,
    tablename,
    indexname,
    pg_size_pretty(pg_relation_size(indexrelid)) AS tamanho_desperdicado
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
  AND idx_scan = 0          -- nunca foi usado
  AND indexname NOT LIKE '%_pkey'  -- ignora PKs (sempre necessárias)
ORDER BY pg_relation_size(indexrelid) DESC;

-- Índices duplicados ou redundantes
SELECT
    a.tablename,
    a.indexname AS indice_a,
    b.indexname AS indice_b,
    a.indexdef  AS definicao_a,
    b.indexdef  AS definicao_b
FROM pg_indexes a
JOIN pg_indexes b ON a.tablename = b.tablename
                  AND a.indexname < b.indexname
                  AND a.indexdef = b.indexdef    -- mesma definição
WHERE a.schemaname = 'public';

-- Rebuild de índice bloated (inchaço após muitos updates/deletes)
REINDEX INDEX public.idx_clientes_email;
REINDEX TABLE public.clientes;   -- rebuilda todos os índices da tabela

-- REINDEX CONCURRENTLY (sem bloquear a tabela — PostgreSQL 12+)
REINDEX INDEX CONCURRENTLY public.idx_pedidos_data_pedido;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ B-tree: índice padrão para =, <, >, BETWEEN, ORDER BY
-- ✓ Índice composto: ordem das colunas importa
-- ✓ UNIQUE INDEX com filtro parcial (WHERE NOT NULL)
-- ✓ Partial index: indexa subconjunto de linhas
-- ✓ Covering index (INCLUDE): index-only scan
-- ✓ Expression index: indexa resultado de função
-- ✓ GIN: arrays, JSONB, full-text search
-- ✓ BRIN: tabelas muito grandes com dados naturalmente ordenados
-- ✓ Estratégias: quando criar e quando não criar
-- ✓ Manutenção: identificar índices não usados, duplicados, rebuild
-- =============================================================================
-- Próximo arquivo: 02_explain_analyze.sql
-- =============================================================================
