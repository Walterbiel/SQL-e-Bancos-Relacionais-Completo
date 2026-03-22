-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 02_filtros_where.sql
-- TEMA: DQL — Filtros avançados, GROUP BY, HAVING e funções de agregação
-- =============================================================================

-- =============================================================================
-- PARTE 1: FUNÇÕES DE AGREGAÇÃO
-- =============================================================================
-- Funções de agregação calculam um valor a partir de um CONJUNTO de linhas.
-- Ignoram valores NULL (exceto COUNT(*)).
-- Funções: COUNT, SUM, AVG, MIN, MAX, STRING_AGG, ARRAY_AGG

-- COUNT: conta linhas
SELECT
    COUNT(*)            AS total_linhas,           -- conta TODAS as linhas (inclui NULL)
    COUNT(cpf)          AS clientes_com_cpf,       -- conta apenas NOT NULL
    COUNT(DISTINCT uf)  AS estados_distintos       -- conta valores únicos
FROM public.clientes;

-- SUM, AVG, MIN, MAX
SELECT
    COUNT(*)            AS total_pedidos,
    SUM(valor_total)    AS receita_total,
    AVG(valor_total)    AS ticket_medio,
    MIN(valor_total)    AS menor_pedido,
    MAX(valor_total)    AS maior_pedido,
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY valor_total) AS mediana,
    STDDEV(valor_total) AS desvio_padrao
FROM public.pedidos;

-- STRING_AGG: concatena strings de um grupo
SELECT
    uf,
    STRING_AGG(nome, ', ' ORDER BY nome) AS clientes_no_estado
FROM public.clientes
WHERE ativo = TRUE
GROUP BY uf
ORDER BY uf;

-- ARRAY_AGG: agrega valores em um array (PostgreSQL)
SELECT
    categoria_id,
    ARRAY_AGG(sku ORDER BY sku) AS skus_da_categoria
FROM public.produtos
WHERE ativo = TRUE
GROUP BY categoria_id;

-- =============================================================================
-- PARTE 2: GROUP BY — AGRUPAMENTO
-- =============================================================================
-- GROUP BY divide as linhas em grupos e aplica funções de agregação.
-- Toda coluna no SELECT (que não seja função de agregação) DEVE estar no GROUP BY.

-- Agrupa pedidos por status
SELECT
    sp.codigo           AS status,
    COUNT(p.pedido_id)  AS total_pedidos,
    SUM(p.valor_total)  AS receita_total
FROM       public.pedidos       p
INNER JOIN public.status_pedido sp ON sp.status_id = p.status_id
GROUP BY   sp.codigo
ORDER BY   receita_total DESC;

-- Agrupa por múltiplas colunas
SELECT
    DATE_TRUNC('month', data_pedido)    AS mes,       -- trunca para início do mês
    sp.codigo                           AS status,
    COUNT(*)                            AS total,
    SUM(valor_total)                    AS receita
FROM       public.pedidos       p
INNER JOIN public.status_pedido sp ON sp.status_id = p.status_id
GROUP BY   DATE_TRUNC('month', data_pedido), sp.codigo
ORDER BY   mes DESC, receita DESC;

-- =============================================================================
-- PARTE 3: HAVING — FILTRO APÓS AGRUPAMENTO
-- =============================================================================
-- WHERE filtra ANTES do GROUP BY (filtra linhas individuais)
-- HAVING filtra DEPOIS do GROUP BY (filtra grupos)

-- Clientes com mais de 5 pedidos
SELECT
    c.cliente_id,
    c.nome,
    COUNT(p.pedido_id)   AS qtd_pedidos,
    SUM(p.valor_total)   AS valor_total
FROM       public.clientes c
INNER JOIN public.pedidos  p ON p.cliente_id = c.cliente_id
GROUP BY   c.cliente_id, c.nome
HAVING     COUNT(p.pedido_id) > 5           -- filtra grupos com mais de 5 pedidos
ORDER BY   qtd_pedidos DESC;

-- HAVING com múltiplas condições
SELECT
    categoria_id,
    COUNT(*)         AS total_produtos,
    AVG(preco_venda) AS preco_medio
FROM public.produtos
WHERE ativo = TRUE                          -- WHERE: filtra produtos ativos (antes do GROUP BY)
GROUP BY categoria_id
HAVING COUNT(*) >= 3                        -- HAVING: só categorias com 3+ produtos
   AND AVG(preco_venda) > 100.00            -- E preço médio acima de R$100
ORDER BY preco_medio DESC;

-- =============================================================================
-- PARTE 4: ROLLUP — SUBTOTAIS E TOTAIS GERAIS
-- =============================================================================
-- GROUP BY ROLLUP gera subtotais automáticos para cada nível de agrupamento.
-- O nível mais externo gera o TOTAL GERAL.

SELECT
    COALESCE(uf, 'TOTAL GERAL')         AS uf,
    COALESCE(cidade, 'Subtotal UF')     AS cidade,
    COUNT(cliente_id)                   AS total_clientes,
    SUM(pontos_fidelidade)              AS total_pontos
FROM public.clientes
WHERE ativo = TRUE
GROUP BY ROLLUP (uf, cidade)             -- gera: (uf, cidade), (uf), ()
ORDER BY uf NULLS LAST, cidade NULLS LAST;

-- =============================================================================
-- PARTE 5: CUBE — TODAS AS COMBINAÇÕES DE SUBTOTAIS
-- =============================================================================
-- CUBE gera subtotais para TODAS as combinações possíveis de colunas.
-- Com N colunas, gera 2^N combinações.

SELECT
    COALESCE(uf,              'Todos os estados') AS uf,
    COALESCE(nivel_fidelidade,'Todos os níveis')  AS nivel_fidelidade,
    COUNT(cliente_id)                             AS total_clientes
FROM public.clientes
WHERE ativo = TRUE
GROUP BY CUBE (uf, nivel_fidelidade)    -- gera: (uf, nivel), (uf), (nivel), ()
ORDER BY uf NULLS LAST, nivel_fidelidade NULLS LAST;

-- =============================================================================
-- PARTE 6: GROUPING SETS — CONTROLE FINO DE SUBTOTAIS
-- =============================================================================
-- GROUPING SETS permite especificar exatamente quais combinações deseja.
-- É a forma mais flexível (ROLLUP e CUBE são casos especiais de GROUPING SETS).

SELECT
    uf,
    DATE_PART('year', criado_em) AS ano,
    COUNT(cliente_id)            AS total_clientes
FROM public.clientes
GROUP BY GROUPING SETS (
    (uf, DATE_PART('year', criado_em)),   -- por estado e ano
    (uf),                                  -- só por estado
    (DATE_PART('year', criado_em)),        -- só por ano
    ()                                     -- total geral
)
ORDER BY uf NULLS LAST, ano NULLS LAST;

-- =============================================================================
-- PARTE 7: FILTER — AGREGAÇÃO CONDICIONAL
-- =============================================================================
-- FILTER permite aplicar diferentes condições em diferentes agregações.
-- Muito mais legível e eficiente que múltiplos CASE WHEN dentro de SUM.

SELECT
    DATE_TRUNC('month', data_pedido)               AS mes,
    COUNT(*)                                        AS total_pedidos,
    -- Conta apenas pedidos entregues
    COUNT(*) FILTER (WHERE sp.codigo = 'ENTREGUE') AS pedidos_entregues,
    -- Soma receita apenas de pedidos entregues
    SUM(valor_total) FILTER (WHERE sp.codigo = 'ENTREGUE') AS receita_entregues,
    -- Conta cancelamentos
    COUNT(*) FILTER (WHERE sp.codigo = 'CANCELADO') AS cancelamentos,
    -- Taxa de cancelamento
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE sp.codigo = 'CANCELADO') / NULLIF(COUNT(*), 0),
        2
    ) AS taxa_cancelamento_pct
FROM       public.pedidos       p
INNER JOIN public.status_pedido sp ON sp.status_id = p.status_id
GROUP BY   DATE_TRUNC('month', data_pedido)
ORDER BY   mes DESC;

-- =============================================================================
-- PARTE 8: FILTROS AVANÇADOS (ANY, ALL, EXISTS)
-- =============================================================================

-- ANY: retorna TRUE se QUALQUER valor da subquery satisfaz a condição
SELECT * FROM public.produtos
WHERE preco_venda > ANY (
    SELECT AVG(preco_venda)
    FROM   public.produtos
    GROUP BY categoria_id
);  -- produtos com preço acima da média de QUALQUER categoria

-- ALL: retorna TRUE se TODOS os valores da subquery satisfazem a condição
SELECT * FROM public.produtos
WHERE preco_venda > ALL (
    SELECT AVG(preco_venda)
    FROM   public.produtos
    GROUP BY categoria_id
);  -- produtos com preço acima da média de TODAS as categorias

-- EXISTS: retorna TRUE se a subquery retorna ALGUMA linha (mais eficiente que IN)
-- Ideal para verificar existência sem se importar com o valor
SELECT c.cliente_id, c.nome
FROM   public.clientes c
WHERE  EXISTS (
    SELECT 1
    FROM   public.pedidos p
    WHERE  p.cliente_id = c.cliente_id
      AND  p.data_pedido >= NOW() - INTERVAL '30 days'
);  -- clientes que fizeram pedido nos últimos 30 dias

-- NOT EXISTS: clientes que NUNCA fizeram pedidos
SELECT c.cliente_id, c.nome, c.criado_em
FROM   public.clientes c
WHERE  NOT EXISTS (
    SELECT 1
    FROM   public.pedidos p
    WHERE  p.cliente_id = c.cliente_id
);

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ Funções de agregação: COUNT, SUM, AVG, MIN, MAX, STDDEV, PERCENTILE
-- ✓ STRING_AGG e ARRAY_AGG
-- ✓ GROUP BY simples e composto
-- ✓ HAVING (filtro pós-agrupamento)
-- ✓ ROLLUP (subtotais hierárquicos)
-- ✓ CUBE (todas as combinações de subtotais)
-- ✓ GROUPING SETS (controle fino)
-- ✓ FILTER (agregação condicional)
-- ✓ ANY, ALL, EXISTS, NOT EXISTS
-- =============================================================================
-- Próximo arquivo: 03_joins.sql
-- =============================================================================
