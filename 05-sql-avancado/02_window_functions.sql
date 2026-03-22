-- =============================================================================
-- MÓDULO 05 — SQL AVANÇADO
-- ARQUIVO: 02_window_functions.sql
-- TEMA: Window Functions (Funções de Janela)
-- =============================================================================
-- Window Functions calculam um valor para cada linha baseado em um CONJUNTO
-- de linhas relacionadas (a "janela"), sem colapsar as linhas em grupos.
-- Diferente de GROUP BY: cada linha permanece visível no resultado.
--
-- Sintaxe:
--   função() OVER (
--       [PARTITION BY coluna]    ← divide em grupos (como GROUP BY sem colapsar)
--       [ORDER BY coluna]        ← define a ordenação dentro da janela
--       [ROWS/RANGE BETWEEN ...] ← define o frame (subconjunto da janela)
--   )
--
-- Categorias:
--   → Ranking: ROW_NUMBER, RANK, DENSE_RANK, NTILE
--   → Analíticas: LAG, LEAD, FIRST_VALUE, LAST_VALUE, NTH_VALUE
--   → Agregação: SUM, AVG, COUNT, MIN, MAX (com OVER)
-- =============================================================================

-- =============================================================================
-- PARTE 1: ROW_NUMBER — numeração única de linhas
-- =============================================================================
-- Atribui um número sequencial único para cada linha dentro da partição.
-- Sem empates: mesmo com valores iguais, números são diferentes.

-- Numera pedidos por cliente (do mais recente para o mais antigo)
SELECT
    pedido_id,
    cliente_id,
    data_pedido,
    valor_total,
    ROW_NUMBER() OVER (
        PARTITION BY cliente_id      -- reinicia a numeração para cada cliente
        ORDER BY data_pedido DESC    -- ordena do mais recente para o mais antigo
    ) AS numero_pedido               -- 1 = pedido mais recente daquele cliente
FROM public.pedidos;

-- Uso prático: pegar apenas o ÚLTIMO pedido de cada cliente (deduplicação)
WITH pedidos_numerados AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY cliente_id
            ORDER BY data_pedido DESC
        ) AS rn
    FROM public.pedidos
)
SELECT *
FROM   pedidos_numerados
WHERE  rn = 1;   -- apenas o mais recente de cada cliente

-- =============================================================================
-- PARTE 2: RANK e DENSE_RANK — ranking com empates
-- =============================================================================

/*
ROW_NUMBER:  1, 2, 3, 4, 5    (sem empates, sempre único)
RANK:        1, 2, 2, 4, 5    (empate → mesmo rank, pula números)
DENSE_RANK:  1, 2, 2, 3, 4    (empate → mesmo rank, NÃO pula números)
*/

-- Ranking de produtos por receita dentro de cada categoria
SELECT
    cat.nome                     AS categoria,
    p.nome                       AS produto,
    SUM(ip.subtotal)             AS receita_total,
    -- RANK: produtos com mesma receita ficam empatados, próximo pula
    RANK() OVER (
        PARTITION BY p.categoria_id
        ORDER BY SUM(ip.subtotal) DESC
    ) AS rank_receita,
    -- DENSE_RANK: não pula posições após empate
    DENSE_RANK() OVER (
        PARTITION BY p.categoria_id
        ORDER BY SUM(ip.subtotal) DESC
    ) AS dense_rank_receita
FROM       public.produtos      p
INNER JOIN public.categorias    cat ON cat.categoria_id = p.categoria_id
INNER JOIN public.itens_pedido  ip  ON ip.produto_id = p.produto_id
GROUP BY   p.categoria_id, p.produto_id, p.nome, cat.nome
ORDER BY   cat.nome, rank_receita;

-- Top 3 clientes por receita em cada UF
WITH cliente_receita AS (
    SELECT
        c.cliente_id,
        c.nome,
        c.uf,
        COALESCE(SUM(p.valor_total), 0) AS receita_total,
        DENSE_RANK() OVER (
            PARTITION BY c.uf
            ORDER BY COALESCE(SUM(p.valor_total), 0) DESC
        ) AS rank_uf
    FROM       public.clientes c
    LEFT JOIN  public.pedidos  p ON p.cliente_id = c.cliente_id
    WHERE      c.ativo = TRUE
    GROUP BY   c.cliente_id, c.nome, c.uf
)
SELECT uf, nome, receita_total, rank_uf
FROM   cliente_receita
WHERE  rank_uf <= 3
ORDER  BY uf, rank_uf;

-- =============================================================================
-- PARTE 3: NTILE — distribui linhas em N buckets
-- =============================================================================
-- Divide as linhas em N grupos de tamanho aproximadamente igual.
-- Útil para quartis, decis, percentis.

-- Divide clientes em 4 quartis por valor gasto (análise de segmentação)
WITH clientes_valor AS (
    SELECT
        c.cliente_id,
        c.nome,
        COALESCE(SUM(p.valor_total), 0) AS total_gasto
    FROM       public.clientes c
    LEFT JOIN  public.pedidos  p ON p.cliente_id = c.cliente_id
    GROUP BY   c.cliente_id, c.nome
)
SELECT
    cliente_id,
    nome,
    total_gasto,
    NTILE(4) OVER (ORDER BY total_gasto DESC) AS quartil,
    CASE NTILE(4) OVER (ORDER BY total_gasto DESC)
        WHEN 1 THEN 'Top 25% (Alto valor)'
        WHEN 2 THEN '26-50% (Médio-alto)'
        WHEN 3 THEN '51-75% (Médio-baixo)'
        WHEN 4 THEN 'Bottom 25% (Baixo valor)'
    END AS segmento
FROM clientes_valor
ORDER BY total_gasto DESC;

-- =============================================================================
-- PARTE 4: LAG e LEAD — acessar linhas anteriores/seguintes
-- =============================================================================
-- LAG: acessa o valor de N linhas ANTERIORES (sem precisar de self-join)
-- LEAD: acessa o valor de N linhas POSTERIORES

-- Crescimento de receita mês a mês (MoM)
WITH receita_mensal AS (
    SELECT
        DATE_TRUNC('month', data_pedido) AS mes,
        SUM(valor_total)                  AS receita
    FROM public.pedidos
    GROUP BY DATE_TRUNC('month', data_pedido)
)
SELECT
    mes,
    TO_CHAR(mes, 'MM/YYYY')   AS mes_ano,
    receita                    AS receita_atual,
    LAG(receita, 1) OVER (ORDER BY mes) AS receita_mes_anterior,   -- 1 período atrás
    LAG(receita, 3) OVER (ORDER BY mes) AS receita_3_meses_atras,  -- 3 períodos atrás
    LEAD(receita, 1) OVER (ORDER BY mes) AS receita_prox_mes,      -- 1 período à frente

    -- Variação absoluta e percentual MoM
    ROUND(receita - LAG(receita, 1) OVER (ORDER BY mes), 2)          AS var_absoluta,
    ROUND(
        100.0 * (receita - LAG(receita, 1) OVER (ORDER BY mes)) /
        NULLIF(LAG(receita, 1) OVER (ORDER BY mes), 0),
        2
    ) AS var_pct_mom,

    -- Variação YoY (Year over Year): compara com mesmo mês do ano anterior
    LAG(receita, 12) OVER (ORDER BY mes) AS receita_ano_anterior,
    ROUND(
        100.0 * (receita - LAG(receita, 12) OVER (ORDER BY mes)) /
        NULLIF(LAG(receita, 12) OVER (ORDER BY mes), 0),
        2
    ) AS var_pct_yoy
FROM receita_mensal
ORDER BY mes DESC;

-- Dias entre pedidos consecutivos de um cliente (comportamento de recompra)
WITH pedidos_ordenados AS (
    SELECT
        cliente_id,
        pedido_id,
        data_pedido,
        LAG(data_pedido) OVER (
            PARTITION BY cliente_id       -- por cliente
            ORDER BY data_pedido         -- do mais antigo ao mais recente
        ) AS pedido_anterior
    FROM public.pedidos
)
SELECT
    cliente_id,
    pedido_id,
    data_pedido,
    pedido_anterior,
    (data_pedido - pedido_anterior::DATE) AS dias_desde_ultimo_pedido
FROM pedidos_ordenados
WHERE pedido_anterior IS NOT NULL
ORDER BY cliente_id, data_pedido;

-- =============================================================================
-- PARTE 5: FIRST_VALUE, LAST_VALUE, NTH_VALUE
-- =============================================================================

-- Compara cada produto com o mais caro e mais barato da sua categoria
SELECT
    p.nome              AS produto,
    cat.nome            AS categoria,
    p.preco_venda,
    FIRST_VALUE(p.nome) OVER (
        PARTITION BY p.categoria_id
        ORDER BY p.preco_venda DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    ) AS produto_mais_caro_categoria,
    LAST_VALUE(p.nome)  OVER (
        PARTITION BY p.categoria_id
        ORDER BY p.preco_venda DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING   -- frame completo
    ) AS produto_mais_barato_categoria,
    -- Diferença para o mais caro da categoria
    FIRST_VALUE(p.preco_venda) OVER (
        PARTITION BY p.categoria_id
        ORDER BY p.preco_venda DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    ) - p.preco_venda   AS diferenca_para_o_mais_caro
FROM       public.produtos   p
INNER JOIN public.categorias cat ON cat.categoria_id = p.categoria_id
WHERE      p.ativo = TRUE
ORDER BY   cat.nome, p.preco_venda DESC;

-- =============================================================================
-- PARTE 6: FRAMES — ROWS BETWEEN e RANGE BETWEEN
-- =============================================================================
-- O FRAME define quais linhas da janela são usadas no cálculo.
-- ROWS BETWEEN: por contagem de linhas
-- RANGE BETWEEN: por intervalo de valores

-- Média móvel de 3 meses (rolling average)
WITH receita_mensal AS (
    SELECT DATE_TRUNC('month', data_pedido) AS mes, SUM(valor_total) AS receita
    FROM public.pedidos GROUP BY DATE_TRUNC('month', data_pedido)
)
SELECT
    mes,
    receita,
    -- Média dos últimos 3 meses (incluindo o atual)
    ROUND(AVG(receita) OVER (
        ORDER BY mes
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW   -- 2 anteriores + atual
    ), 2) AS media_movel_3m,

    -- Total acumulado desde o início (running total)
    SUM(receita) OVER (
        ORDER BY mes
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW  -- desde o início até atual
    ) AS receita_acumulada,

    -- Percentual acumulado
    ROUND(
        100.0 * SUM(receita) OVER (ORDER BY mes ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
        / SUM(receita) OVER (),    -- total geral (janela completa)
        2
    ) AS pct_acumulado
FROM receita_mensal
ORDER BY mes;

-- =============================================================================
-- PARTE 7: PERCENTILE_CONT e PERCENTILE_DISC
-- =============================================================================

-- Distribuição de percentis de ticket médio por UF
SELECT
    c.uf,
    COUNT(DISTINCT p.pedido_id)                                  AS total_pedidos,
    ROUND(AVG(p.valor_total), 2)                                 AS media,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY p.valor_total)::NUMERIC, 2) AS p25,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY p.valor_total)::NUMERIC, 2) AS mediana,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY p.valor_total)::NUMERIC, 2) AS p75,
    ROUND(PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY p.valor_total)::NUMERIC, 2) AS p90,
    ROUND(PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY p.valor_total)::NUMERIC, 2) AS p99
FROM       public.pedidos  p
INNER JOIN public.clientes c ON c.cliente_id = p.cliente_id
GROUP BY   c.uf
ORDER BY   mediana DESC;

-- =============================================================================
-- PARTE 8: CLÁUSULA WINDOW (reutilizar definição de janela)
-- =============================================================================
-- Evita repetir a definição OVER(...) quando múltiplas funções usam a mesma janela.

SELECT
    pedido_id,
    cliente_id,
    data_pedido,
    valor_total,
    -- Todas estas funções usam a mesma janela definida no final
    ROW_NUMBER()  OVER w  AS numero,
    SUM(valor_total) OVER w AS acumulado,
    AVG(valor_total) OVER w AS media_movel
FROM public.pedidos
WINDOW w AS (                          -- define a janela reutilizável
    PARTITION BY cliente_id
    ORDER BY data_pedido
    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
)
ORDER BY cliente_id, data_pedido;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ ROW_NUMBER: numeração única (deduplicação, pegar último registro)
-- ✓ RANK e DENSE_RANK: ranking com empates
-- ✓ NTILE: quartis, decis, segmentação
-- ✓ LAG e LEAD: acesso a linhas anteriores/posteriores (MoM, YoY)
-- ✓ FIRST_VALUE, LAST_VALUE, NTH_VALUE: comparação com extremos
-- ✓ ROWS BETWEEN: média móvel, running total, acumulado
-- ✓ PERCENTILE_CONT: percentis estatísticos
-- ✓ WINDOW clause: reutilização de definição de janela
-- =============================================================================
