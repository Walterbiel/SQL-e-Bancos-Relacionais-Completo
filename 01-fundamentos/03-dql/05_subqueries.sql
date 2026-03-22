-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 05_subqueries.sql
-- TEMA: DQL — Subqueries (subconsultas)
-- =============================================================================
-- Subquery = uma query dentro de outra query.
-- Pode aparecer em: SELECT, FROM, WHERE, HAVING, JOIN.
-- Tipos:
--   → Escalar: retorna exatamente 1 coluna e 1 linha
--   → Linha única: retorna 1 linha com várias colunas
--   → Tabela (derivada): retorna várias linhas e colunas
--   → Correlacionada: referencia colunas da query externa (executada por linha)
-- =============================================================================

-- =============================================================================
-- PARTE 1: SUBQUERY ESCALAR (no SELECT e no WHERE)
-- =============================================================================

-- No SELECT: comparar cada produto com a média geral
SELECT
    produto_id,
    nome,
    preco_venda,
    (SELECT AVG(preco_venda) FROM public.produtos WHERE ativo = TRUE) AS media_geral,
    preco_venda - (SELECT AVG(preco_venda) FROM public.produtos WHERE ativo = TRUE) AS diff_media
FROM public.produtos
WHERE ativo = TRUE;

-- No WHERE: produtos com preço acima da média
SELECT produto_id, nome, preco_venda
FROM   public.produtos
WHERE  preco_venda > (SELECT AVG(preco_venda) FROM public.produtos WHERE ativo = TRUE)
ORDER BY preco_venda;

-- =============================================================================
-- PARTE 2: SUBQUERY NO FROM (tabela derivada / inline view)
-- =============================================================================

-- A subquery no FROM cria uma "tabela temporária" para a query externa usar
SELECT
    resumo.uf,
    resumo.total_clientes,
    resumo.ticket_medio,
    RANK() OVER (ORDER BY resumo.total_clientes DESC) AS ranking_clientes
FROM (
    -- subquery: calcula métricas por UF
    SELECT
        c.uf,
        COUNT(DISTINCT c.cliente_id)             AS total_clientes,
        ROUND(AVG(p.valor_total), 2)              AS ticket_medio,
        COALESCE(SUM(p.valor_total), 0)           AS receita_total
    FROM       public.clientes c
    LEFT JOIN  public.pedidos  p ON p.cliente_id = c.cliente_id
    WHERE      c.ativo = TRUE
    GROUP BY   c.uf
) AS resumo
WHERE resumo.total_clientes > 0
ORDER BY resumo.total_clientes DESC;

-- =============================================================================
-- PARTE 3: SUBQUERY CORRELACIONADA
-- =============================================================================
-- Executa UMA VEZ POR LINHA da query externa.
-- Referencia coluna(s) da query externa.
-- Pode ser lenta em grandes volumes — prefira CTEs ou JOINs quando possível.

-- Para cada produto, exibe a última data de venda
SELECT
    p.produto_id,
    p.nome,
    p.preco_venda,
    (
        SELECT MAX(ped.data_pedido)
        FROM   public.itens_pedido ip
        JOIN   public.pedidos      ped ON ped.pedido_id = ip.pedido_id
        WHERE  ip.produto_id = p.produto_id   -- correlação com a query externa
    ) AS ultima_venda
FROM public.produtos p
WHERE p.ativo = TRUE
ORDER BY ultima_venda DESC NULLS LAST;

-- Clientes cujo último pedido foi há mais de 6 meses (potenciais churns)
SELECT
    c.cliente_id,
    c.nome,
    c.email,
    (
        SELECT MAX(p.data_pedido)
        FROM   public.pedidos p
        WHERE  p.cliente_id = c.cliente_id   -- correlação
    ) AS ultimo_pedido
FROM public.clientes c
WHERE c.ativo = TRUE
  AND (
    SELECT MAX(p.data_pedido)
    FROM   public.pedidos p
    WHERE  p.cliente_id = c.cliente_id
  ) < NOW() - INTERVAL '6 months'
ORDER BY ultimo_pedido ASC;

-- =============================================================================
-- PARTE 4: OPERADORES DE CONJUNTO (UNION, INTERSECT, EXCEPT)
-- =============================================================================

-- UNION: combina resultados de duas queries (remove duplicatas)
-- UNION ALL: combina sem remover duplicatas (mais rápido)
-- As queries devem ter o mesmo número de colunas e tipos compatíveis.

-- Todos os contatos (clientes + funcionários) em uma lista unificada
SELECT
    'Cliente'            AS tipo,
    cliente_id           AS id,
    nome,
    email
FROM public.clientes
WHERE ativo = TRUE

UNION ALL    -- UNION ALL é mais rápido (não precisa detectar duplicatas)

SELECT
    'Funcionário'        AS tipo,
    funcionario_id       AS id,
    nome,
    email
FROM public.funcionarios
WHERE ativo = TRUE

ORDER BY tipo, nome;

-- UNION (com remoção de duplicatas): estados que têm clientes OU funcionários
SELECT uf FROM public.clientes  WHERE uf IS NOT NULL
UNION
SELECT uf FROM public.funcionarios WHERE uf IS NOT NULL
ORDER BY uf;

-- INTERSECT: apenas estados que têm tanto clientes QUANTO funcionários
SELECT uf FROM public.clientes    WHERE uf IS NOT NULL
INTERSECT
SELECT uf FROM public.funcionarios WHERE uf IS NOT NULL
ORDER BY uf;

-- EXCEPT: estados com clientes mas SEM funcionários
SELECT uf FROM public.clientes    WHERE uf IS NOT NULL
EXCEPT
SELECT uf FROM public.funcionarios WHERE uf IS NOT NULL
ORDER BY uf;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ Subquery escalar (SELECT e WHERE)
-- ✓ Subquery no FROM (inline view / tabela derivada)
-- ✓ Subquery correlacionada (executada por linha)
-- ✓ UNION / UNION ALL (combinar resultados)
-- ✓ INTERSECT (interseção)
-- ✓ EXCEPT (diferença de conjuntos)
-- =============================================================================
-- Próximo módulo: 04-dcl — GRANT, REVOKE, controle de acesso
-- =============================================================================
