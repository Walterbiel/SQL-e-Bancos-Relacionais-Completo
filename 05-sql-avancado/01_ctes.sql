-- =============================================================================
-- MÓDULO 05 — SQL AVANÇADO
-- ARQUIVO: 01_ctes.sql
-- TEMA: CTEs — Common Table Expressions (WITH)
-- =============================================================================
-- CTE = consulta nomeada e temporária definida antes da query principal.
-- Benefícios:
--   → Legibilidade: divide queries complexas em partes nomeadas
--   → Reutilização: o mesmo CTE pode ser referenciado múltiplas vezes
--   → Recursividade: CTEs recursivos percorrem hierarquias e grafos
--   → Materialização: pode forçar que o resultado seja calculado uma vez
-- =============================================================================

-- =============================================================================
-- PARTE 1: CTE SIMPLES (WITH)
-- =============================================================================

-- Forma sem CTE (difícil de ler):
SELECT c.nome, sub.total_gasto, sub.qtd_pedidos
FROM public.clientes c
JOIN (
    SELECT cliente_id, SUM(valor_total) AS total_gasto, COUNT(*) AS qtd_pedidos
    FROM public.pedidos GROUP BY cliente_id
) sub ON sub.cliente_id = c.cliente_id
WHERE sub.total_gasto > 1000;

-- Mesma query COM CTE (muito mais legível):
WITH resumo_pedidos AS (
    -- CTE 1: agrega pedidos por cliente
    SELECT
        cliente_id,
        SUM(valor_total)    AS total_gasto,
        COUNT(pedido_id)    AS qtd_pedidos,
        MAX(data_pedido)    AS ultimo_pedido
    FROM   public.pedidos
    GROUP  BY cliente_id
)
SELECT
    c.nome,
    r.total_gasto,
    r.qtd_pedidos,
    r.ultimo_pedido
FROM       public.clientes    c
INNER JOIN resumo_pedidos     r ON r.cliente_id = c.cliente_id
WHERE      r.total_gasto > 1000
ORDER BY   r.total_gasto DESC;

-- =============================================================================
-- PARTE 2: MÚLTIPLOS CTEs (query em etapas — pipeline analítico)
-- =============================================================================

WITH
-- Etapa 1: calcula métricas base de vendas por mês
vendas_mensais AS (
    SELECT
        DATE_TRUNC('month', data_pedido)    AS mes,
        COUNT(DISTINCT cliente_id)           AS clientes_ativos,
        COUNT(pedido_id)                     AS total_pedidos,
        SUM(valor_total)                     AS receita_bruta,
        SUM(desconto)                        AS descontos_totais
    FROM   public.pedidos
    WHERE  status_id NOT IN (
        SELECT status_id FROM public.status_pedido WHERE codigo IN ('CANCELADO','DEVOLVIDO')
    )
    GROUP  BY DATE_TRUNC('month', data_pedido)
),

-- Etapa 2: calcula crescimento em relação ao mês anterior (usa CTE anterior)
crescimento AS (
    SELECT
        mes,
        receita_bruta,
        LAG(receita_bruta) OVER (ORDER BY mes)   AS receita_anterior,
        LAG(clientes_ativos) OVER (ORDER BY mes) AS clientes_mes_anterior
    FROM vendas_mensais
),

-- Etapa 3: adiciona métricas de crescimento percentual
metricas_finais AS (
    SELECT
        v.mes,
        TO_CHAR(v.mes, 'MM/YYYY')   AS mes_ano,
        v.clientes_ativos,
        v.total_pedidos,
        ROUND(v.receita_bruta, 2)   AS receita_liquida,
        ROUND(v.descontos_totais, 2) AS descontos,
        ROUND(
            100.0 * (c.receita_bruta - c.receita_anterior) / NULLIF(c.receita_anterior, 0),
            2
        )                           AS crescimento_receita_pct
    FROM       vendas_mensais v
    INNER JOIN crescimento    c ON c.mes = v.mes
)

-- Query final: usa o CTE da etapa 3
SELECT *
FROM   metricas_finais
WHERE  mes >= '2024-01-01'
ORDER  BY mes DESC;

-- =============================================================================
-- PARTE 3: CTE RECURSIVO — HIERARQUIAS E GRAFOS
-- =============================================================================
-- CTEs recursivos permitem percorrer estruturas hierárquicas:
-- organogramas, categorias aninhadas, caminhos em grafos.
--
-- Sintaxe:
-- WITH RECURSIVE nome AS (
--     <âncora: caso base — não referencia o CTE>
--     UNION ALL
--     <parte recursiva — referencia o próprio CTE>
-- )

-- Exemplo 1: Hierarquia de funcionários (quem reporta a quem)
WITH RECURSIVE hierarquia AS (
    -- Âncora: começa pelos gestores sem gerente (topo da hierarquia)
    SELECT
        funcionario_id,
        nome,
        cargo,
        gerente_id,
        0                   AS nivel,          -- nível na hierarquia (0 = topo)
        nome::TEXT          AS caminho          -- caminho completo na hierarquia
    FROM public.funcionarios
    WHERE gerente_id IS NULL                   -- sem gerente = topo

    UNION ALL

    -- Parte recursiva: adiciona subordinados de cada funcionário já na CTE
    SELECT
        f.funcionario_id,
        f.nome,
        f.cargo,
        f.gerente_id,
        h.nivel + 1         AS nivel,           -- cada nível aprofunda +1
        h.caminho || ' → ' || f.nome AS caminho -- acumula o caminho
    FROM       public.funcionarios f
    INNER JOIN hierarquia          h ON h.funcionario_id = f.gerente_id
    WHERE      h.nivel < 10                     -- limite de profundidade (evita loop infinito)
)
SELECT
    REPEAT('  ', nivel) || nome    AS estrutura,   -- indentação visual por nível
    cargo,
    nivel,
    caminho
FROM   hierarquia
ORDER  BY caminho;

-- Exemplo 2: Categorias aninhadas (árvore de categorias)
-- Adiciona suporte a subcategorias
ALTER TABLE public.categorias
    ADD COLUMN IF NOT EXISTS categoria_pai_id INT REFERENCES public.categorias(categoria_id);

WITH RECURSIVE arvore_categorias AS (
    -- Âncora: categorias raiz (sem pai)
    SELECT
        categoria_id,
        nome,
        categoria_pai_id,
        0                           AS profundidade,
        ARRAY[categoria_id]         AS caminho_ids,    -- array do caminho
        nome::TEXT                  AS caminho_nomes
    FROM public.categorias
    WHERE categoria_pai_id IS NULL

    UNION ALL

    SELECT
        c.categoria_id,
        c.nome,
        c.categoria_pai_id,
        ac.profundidade + 1,
        ac.caminho_ids  || c.categoria_id,
        ac.caminho_nomes || ' > ' || c.nome
    FROM       public.categorias    c
    INNER JOIN arvore_categorias   ac ON ac.categoria_id = c.categoria_pai_id
)
SELECT
    REPEAT('  ', profundidade) || nome AS categoria,
    profundidade                        AS nivel,
    caminho_nomes
FROM   arvore_categorias
ORDER  BY caminho_ids;

-- Exemplo 3: Calcular total acumulado por mês (sequência numérica)
WITH RECURSIVE meses AS (
    SELECT
        1               AS numero,
        '2024-01-01'::DATE AS data_inicio
    UNION ALL
    SELECT
        numero + 1,
        data_inicio + INTERVAL '1 month'
    FROM meses
    WHERE numero < 12   -- 12 meses
)
SELECT
    numero          AS mes,
    TO_CHAR(data_inicio, 'Month YYYY') AS mes_nome
FROM meses;

-- =============================================================================
-- PARTE 4: CTE COM DML (INSERT, UPDATE, DELETE + RETURNING)
-- =============================================================================

-- Arquiva e deleta em uma única instrução
WITH registros_arquivados AS (
    DELETE FROM public.log_pedidos
    WHERE  alterado_em < NOW() - INTERVAL '2 years'
    RETURNING *   -- captura os registros deletados
)
-- Aqui poderíamos inserir em tabela de arquivo:
SELECT COUNT(*) AS registros_arquivados FROM registros_arquivados;

-- Pipeline de ETL com múltiplos DML em CTEs
WITH
-- Passo 1: identifica clientes para upgrade
clientes_upgrade AS (
    SELECT cliente_id
    FROM   public.clientes
    WHERE  pontos_fidelidade >= 1000
      AND  nivel_fidelidade = 'bronze'
),
-- Passo 2: atualiza o nível deles
clientes_atualizados AS (
    UPDATE public.clientes c
    SET    nivel_fidelidade = 'prata',
           atualizado_em    = NOW()
    FROM   clientes_upgrade cu
    WHERE  c.cliente_id = cu.cliente_id
    RETURNING c.cliente_id, c.nome, c.email
)
-- Passo 3: retorna quem foi atualizado
SELECT * FROM clientes_atualizados;

-- =============================================================================
-- PARTE 5: MATERIALIZAÇÃO DE CTEs (MATERIALIZED vs NOT MATERIALIZED)
-- =============================================================================
-- PostgreSQL 12+: por padrão CTEs são "NOT MATERIALIZED" (inline — o planner
-- pode otimizar como se fosse uma subquery).
-- Force MATERIALIZED quando:
--   → O CTE tem efeitos colaterais (DML + RETURNING)
--   → Você quer garantir que seja calculado UMA VEZ só

-- MATERIALIZED: calcula o CTE uma vez e armazena temporariamente
WITH produtos_caros AS MATERIALIZED (   -- força cálculo único
    SELECT produto_id, nome, preco_venda
    FROM   public.produtos
    WHERE  preco_venda > 500
      AND  ativo = TRUE
)
SELECT p.*, c.nome AS categoria
FROM       produtos_caros       p
INNER JOIN public.categorias    c ON c.categoria_id = (
    SELECT categoria_id FROM public.produtos WHERE produto_id = p.produto_id
);

-- NOT MATERIALIZED (padrão): permite ao planner "inlinear" o CTE
WITH clientes_sp AS NOT MATERIALIZED (
    SELECT * FROM public.clientes WHERE uf = 'SP'
)
SELECT COUNT(*) FROM clientes_sp WHERE ativo = TRUE;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ CTE simples (WITH) — clareza e reutilização
-- ✓ Múltiplos CTEs encadeados (pipeline analítico em etapas)
-- ✓ CTE recursivo: hierarquias, árvores, grafos
-- ✓ Limite de profundidade em recursivos (evitar loops infinitos)
-- ✓ Acumulação de caminho em array e texto
-- ✓ CTE com DML (DELETE/UPDATE + RETURNING)
-- ✓ MATERIALIZED vs NOT MATERIALIZED
-- =============================================================================
-- Próximo arquivo: 02_window_functions.sql
-- =============================================================================
