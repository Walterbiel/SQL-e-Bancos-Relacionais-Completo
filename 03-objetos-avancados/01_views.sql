-- =============================================================================
-- MÓDULO 03 — OBJETOS AVANÇADOS
-- ARQUIVO: 01_views.sql
-- TEMA: VIEWs — Visões e Materialized Views
-- =============================================================================
-- VIEW = consulta SQL salva com um nome, como uma "tabela virtual".
-- Benefícios: abstração, segurança, reutilização, simplificação.
-- Tipos: VIEW simples, VIEW complexa, MATERIALIZED VIEW
-- =============================================================================

-- =============================================================================
-- PARTE 1: VIEW SIMPLES
-- =============================================================================

-- View de clientes ativos com informações enriquecidas
CREATE OR REPLACE VIEW public.vw_clientes_ativos AS
SELECT
    c.cliente_id,
    c.nome,
    c.email,
    c.uf,
    c.cidade,
    r.nome              AS regiao,
    c.nivel_fidelidade,
    c.pontos_fidelidade,
    c.criado_em,
    DATE_PART('year', AGE(c.data_nascimento))::INT AS idade
FROM       public.clientes c
LEFT JOIN  public.regioes  r ON r.regiao_id = c.regiao_id
WHERE      c.ativo = TRUE;

COMMENT ON VIEW public.vw_clientes_ativos IS
    'Clientes ativos com informações de região e idade calculada.';

-- =============================================================================
-- PARTE 2: VIEW DE PEDIDOS COM CONTEXTO COMPLETO
-- =============================================================================

CREATE OR REPLACE VIEW public.vw_pedidos_completo AS
SELECT
    p.pedido_id,
    p.data_pedido,
    p.canal_venda,
    -- Cliente
    c.nome          AS cliente_nome,
    c.email         AS cliente_email,
    c.uf            AS cliente_uf,
    -- Status
    sp.codigo       AS status_codigo,
    sp.descricao    AS status_descricao,
    -- Valores
    p.valor_subtotal,
    p.desconto,
    p.valor_frete,
    p.valor_total,
    -- Itens (agregados)
    COUNT(ip.item_id)               AS qtd_itens,
    SUM(ip.quantidade)              AS qtd_unidades,
    -- Pagamento
    pag.metodo      AS metodo_pagamento,
    pag.status      AS status_pagamento
FROM       public.pedidos       p
INNER JOIN public.clientes      c   ON c.cliente_id   = p.cliente_id
INNER JOIN public.status_pedido sp  ON sp.status_id   = p.status_id
LEFT JOIN  public.itens_pedido  ip  ON ip.pedido_id   = p.pedido_id
LEFT JOIN  public.pagamentos    pag ON pag.pedido_id  = p.pedido_id
GROUP BY
    p.pedido_id, p.data_pedido, p.canal_venda,
    c.nome, c.email, c.uf,
    sp.codigo, sp.descricao,
    p.valor_subtotal, p.desconto, p.valor_frete, p.valor_total,
    pag.metodo, pag.status;

-- =============================================================================
-- PARTE 3: VIEW COM LÓGICA DE NEGÓCIO ENCAPSULADA
-- =============================================================================

-- View de KPIs de vendas por mês (lógica complexa em um lugar só)
CREATE OR REPLACE VIEW public.vw_kpi_vendas_mensal AS
WITH vendas_mes AS (
    SELECT
        DATE_TRUNC('month', data_pedido)    AS mes,
        COUNT(DISTINCT pedido_id)            AS pedidos,
        COUNT(DISTINCT cliente_id)           AS clientes_unicos,
        SUM(valor_total)                     AS receita,
        AVG(valor_total)                     AS ticket_medio
    FROM   public.pedidos
    WHERE  status_id NOT IN (
        SELECT status_id FROM public.status_pedido WHERE codigo IN ('CANCELADO', 'DEVOLVIDO')
    )
    GROUP BY DATE_TRUNC('month', data_pedido)
),
mes_anterior AS (
    SELECT
        mes,
        LAG(receita)  OVER (ORDER BY mes) AS receita_mes_anterior,
        LAG(pedidos)  OVER (ORDER BY mes) AS pedidos_mes_anterior
    FROM vendas_mes
)
SELECT
    v.mes,
    TO_CHAR(v.mes, 'MM/YYYY')   AS mes_ano,
    v.pedidos,
    v.clientes_unicos,
    ROUND(v.receita, 2)          AS receita,
    ROUND(v.ticket_medio, 2)     AS ticket_medio,
    -- Crescimento MoM (Month over Month)
    ROUND(
        100.0 * (v.receita - m.receita_mes_anterior) / NULLIF(m.receita_mes_anterior, 0), 2
    )                            AS crescimento_receita_pct,
    ROUND(
        100.0 * (v.pedidos - m.pedidos_mes_anterior) / NULLIF(m.pedidos_mes_anterior::NUMERIC, 0), 2
    )                            AS crescimento_pedidos_pct
FROM vendas_mes v
JOIN mes_anterior m ON m.mes = v.mes
ORDER BY v.mes DESC;

-- =============================================================================
-- PARTE 4: UPDATABLE VIEWS (views atualizáveis)
-- =============================================================================
-- Views simples (sem GROUP BY, DISTINCT, funções de agregação, UNION)
-- podem ser atualizadas diretamente como se fossem tabelas.

-- Esta view simples é atualizável
CREATE OR REPLACE VIEW public.vw_produtos_ativos AS
SELECT produto_id, nome, sku, preco_venda, estoque_atual, categoria_id
FROM   public.produtos
WHERE  ativo = TRUE;

-- Pode fazer UPDATE na view (afeta a tabela base)
UPDATE public.vw_produtos_ativos
SET    preco_venda = preco_venda * 1.05   -- reajuste de 5%
WHERE  categoria_id = 2;

-- WITH CHECK OPTION: garante que updates/inserts não violem o WHERE da view
CREATE OR REPLACE VIEW public.vw_produtos_estoque_critico AS
SELECT produto_id, nome, estoque_atual, estoque_minimo
FROM   public.produtos
WHERE  estoque_atual < estoque_minimo
WITH CHECK OPTION;   -- impede inserir/atualizar produto que não satisfaça a condição da view

-- =============================================================================
-- PARTE 5: MATERIALIZED VIEW — view com dados físicos armazenados
-- =============================================================================
-- MATERIALIZED VIEW armazena o resultado da query em disco.
-- Muito mais rápida para consultas pesadas (resultado já calculado).
-- Desvantagem: dados ficam desatualizados até o próximo REFRESH.

-- Cria materialized view de resumo de vendas por produto
CREATE MATERIALIZED VIEW IF NOT EXISTS public.mv_resumo_vendas_produto AS
SELECT
    prod.produto_id,
    prod.nome                       AS produto,
    prod.sku,
    cat.nome                        AS categoria,
    COUNT(DISTINCT p.pedido_id)     AS total_pedidos,
    SUM(ip.quantidade)              AS total_unidades,
    SUM(ip.subtotal)                AS receita_total,
    AVG(ip.preco_unitario)          AS preco_medio_venda,
    MIN(p.data_pedido)              AS primeira_venda,
    MAX(p.data_pedido)              AS ultima_venda
FROM       public.produtos       prod
INNER JOIN public.categorias     cat  ON cat.categoria_id = prod.categoria_id
LEFT JOIN  public.itens_pedido   ip   ON ip.produto_id = prod.produto_id
LEFT JOIN  public.pedidos        p    ON p.pedido_id   = ip.pedido_id
GROUP BY prod.produto_id, prod.nome, prod.sku, cat.nome
WITH DATA;   -- WITH DATA = materializa agora; WITHOUT DATA = cria vazia

COMMENT ON MATERIALIZED VIEW public.mv_resumo_vendas_produto IS
    'Resumo de vendas por produto. Atualizar diariamente com REFRESH.';

-- Índice na materialized view (possível, diferente de view normal)
CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_vendas_produto
    ON public.mv_resumo_vendas_produto(produto_id);

CREATE INDEX IF NOT EXISTS idx_mv_vendas_categoria
    ON public.mv_resumo_vendas_produto(categoria);

-- Atualiza os dados da materialized view
-- CONCURRENTLY: permite leituras durante o refresh (sem bloquear)
-- (requer índice UNIQUE na MV)
REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_resumo_vendas_produto;

-- Sem CONCURRENTLY (mais rápido, mas bloqueia durante refresh)
-- REFRESH MATERIALIZED VIEW public.mv_resumo_vendas_produto;

-- Quando agendar o REFRESH? Use pg_cron ou cron do sistema:
-- 0 6 * * * psql -c "REFRESH MATERIALIZED VIEW CONCURRENTLY public.mv_resumo_vendas_produto;"

-- =============================================================================
-- PARTE 6: GERENCIAMENTO DE VIEWS
-- =============================================================================

-- Lista todas as views do schema public
SELECT
    viewname                AS nome_view,
    schemaname              AS schema,
    pg_size_pretty(pg_relation_size(schemaname || '.' || viewname)) AS tamanho
FROM pg_views
WHERE schemaname = 'public'
ORDER BY viewname;

-- Lista materialized views
SELECT
    schemaname,
    matviewname             AS nome_mv,
    ispopulated             AS esta_populada,
    pg_size_pretty(pg_relation_size(schemaname || '.' || matviewname)) AS tamanho
FROM pg_matviews
WHERE schemaname = 'public'
ORDER BY matviewname;

-- Mostra a definição SQL de uma view
SELECT pg_get_viewdef('public.vw_pedidos_completo', TRUE);

-- Remove view (DROP VIEW)
-- DROP VIEW IF EXISTS public.vw_clientes_ativos;
-- DROP MATERIALIZED VIEW IF EXISTS public.mv_resumo_vendas_produto;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ VIEW simples: abstração e reutilização
-- ✓ VIEW complexa: lógica de negócio encapsulada com CTEs
-- ✓ VIEW com KPIs: window functions integradas
-- ✓ UPDATABLE VIEW: views que aceitam DML
-- ✓ WITH CHECK OPTION: garante consistência em updates
-- ✓ MATERIALIZED VIEW: performance para dados pesados
-- ✓ REFRESH MATERIALIZED VIEW CONCURRENTLY
-- ✓ Índices em materialized views
-- ✓ Gerenciamento: listar, inspecionar, remover views
-- =============================================================================
-- Próximo arquivo: 02_stored_procedures.sql
-- =============================================================================
