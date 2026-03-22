-- =============================================================================
-- MÓDULO 02 — MODELAGEM RELACIONAL
-- ARQUIVO: 02_modelo_dimensional.sql
-- TEMA: Modelagem Dimensional — Star Schema e Snowflake Schema
-- =============================================================================
-- MODELAGEM DIMENSIONAL foi desenvolvida por Ralph Kimball.
-- Otimizada para ANÁLISE DE DADOS, não para operações transacionais.
--
-- Conceitos centrais:
--   → TABELA FATO: armazena métricas/eventos do negócio (o QUE aconteceu)
--   → TABELA DIMENSÃO: armazena contexto/atributos (QUEM, QUANDO, ONDE, O QUÊ)
--   → SURROGATE KEY (SK): chave substituta gerada pelo DW (independente de origem)
--   → NATURAL KEY (NK): chave original do sistema fonte (CPF, SKU, ID do OLTP)
--
-- STAR SCHEMA: fato no centro, dimensões ao redor (denormalizadas)
-- SNOWFLAKE SCHEMA: dimensões também normalizadas (sub-dimensões)
-- =============================================================================

-- =============================================================================
-- PARTE 1: DIMENSÃO TEMPO (dim_tempo)
-- =============================================================================
-- A dimensão tempo é especial e quase universal em todo DW.
-- É pré-populada com todos os dias de um período.
-- Permite filtrar por ano, trimestre, mês, semana, dia da semana, etc.

CREATE TABLE IF NOT EXISTS dw.dim_tempo (
    -- Surrogate key: formato YYYYMMDD (compacto e legível)
    sk_data        INT            PRIMARY KEY,   -- ex: 20240115 para 15/Jan/2024
    data_completa  DATE           NOT NULL UNIQUE,
    ano            SMALLINT       NOT NULL,
    trimestre      SMALLINT       NOT NULL,       -- 1 a 4
    mes            SMALLINT       NOT NULL,       -- 1 a 12
    mes_nome       VARCHAR(20)    NOT NULL,       -- Janeiro, Fevereiro...
    mes_abrev      CHAR(3)        NOT NULL,       -- Jan, Fev, Mar...
    semana_ano     SMALLINT       NOT NULL,       -- semana do ano (1 a 53)
    dia_mes        SMALLINT       NOT NULL,       -- dia do mês (1 a 31)
    dia_semana     SMALLINT       NOT NULL,       -- 1=domingo, 7=sábado
    dia_semana_nome VARCHAR(20)   NOT NULL,       -- Domingo, Segunda...
    dia_ano        SMALLINT       NOT NULL,       -- dia do ano (1 a 366)
    flag_fim_semana BOOLEAN       NOT NULL,       -- TRUE se sábado ou domingo
    flag_feriado   BOOLEAN        NOT NULL DEFAULT FALSE,
    descricao_feriado VARCHAR(100),
    -- Campos úteis para análise
    ano_mes        CHAR(7)        NOT NULL,       -- '2024-01' (para GROUP BY mensal)
    ano_trimestre  CHAR(7)        NOT NULL,       -- '2024-T1'
    semestre       SMALLINT       NOT NULL        -- 1 ou 2
);

COMMENT ON TABLE dw.dim_tempo IS
    'Dimensão tempo — pré-populada com todos os dias do período de análise.';

-- Popula a dimensão tempo (10 anos: 2020 a 2029)
INSERT INTO dw.dim_tempo
SELECT
    -- Surrogate key: YYYYMMDD
    TO_CHAR(d, 'YYYYMMDD')::INT                          AS sk_data,
    d::DATE                                              AS data_completa,
    EXTRACT(YEAR    FROM d)::SMALLINT                    AS ano,
    EXTRACT(QUARTER FROM d)::SMALLINT                    AS trimestre,
    EXTRACT(MONTH   FROM d)::SMALLINT                    AS mes,
    TO_CHAR(d, 'TMMonth')                                AS mes_nome,    -- nome em português
    TO_CHAR(d, 'TMMon')                                  AS mes_abrev,
    EXTRACT(WEEK    FROM d)::SMALLINT                    AS semana_ano,
    EXTRACT(DAY     FROM d)::SMALLINT                    AS dia_mes,
    EXTRACT(DOW     FROM d)::SMALLINT + 1                AS dia_semana,  -- 1=dom, 7=sab
    TO_CHAR(d, 'TMDay')                                  AS dia_semana_nome,
    EXTRACT(DOY     FROM d)::SMALLINT                    AS dia_ano,
    EXTRACT(DOW FROM d) IN (0, 6)                        AS flag_fim_semana,
    FALSE                                                AS flag_feriado,
    NULL                                                 AS descricao_feriado,
    TO_CHAR(d, 'YYYY-MM')                                AS ano_mes,
    EXTRACT(YEAR FROM d) || '-T' || EXTRACT(QUARTER FROM d) AS ano_trimestre,
    CASE WHEN EXTRACT(MONTH FROM d) <= 6 THEN 1 ELSE 2 END::SMALLINT AS semestre
FROM generate_series('2020-01-01'::DATE, '2029-12-31'::DATE, '1 day') AS d
ON CONFLICT DO NOTHING;

-- Marca feriados nacionais de 2024 (exemplo)
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Ano Novo'            WHERE data_completa = '2024-01-01';
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Carnaval'            WHERE data_completa IN ('2024-02-12','2024-02-13');
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Tiradentes'          WHERE data_completa = '2024-04-21';
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Dia do Trabalho'     WHERE data_completa = '2024-05-01';
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Independência'       WHERE data_completa = '2024-09-07';
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Nossa Sra. Aparecida' WHERE data_completa = '2024-10-12';
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Finados'             WHERE data_completa = '2024-11-02';
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Proclamação República' WHERE data_completa = '2024-11-15';
UPDATE dw.dim_tempo SET flag_feriado = TRUE, descricao_feriado = 'Natal'               WHERE data_completa = '2024-12-25';

-- =============================================================================
-- PARTE 2: DIMENSÃO CLIENTE (dim_clientes)
-- =============================================================================

CREATE TABLE IF NOT EXISTS dw.dim_clientes (
    -- Surrogate key: independente do sistema fonte
    sk_cliente         SERIAL          PRIMARY KEY,

    -- Natural key: referência ao ID original (para rastrear a origem)
    nk_cliente_id      INT             NOT NULL,    -- cliente_id do sistema OLTP

    -- Atributos descritivos (contexto para análise)
    nome               VARCHAR(200)    NOT NULL,
    email              VARCHAR(254),
    uf                 CHAR(2),
    cidade             VARCHAR(100),
    regiao             VARCHAR(50),
    nivel_fidelidade   VARCHAR(20),
    faixa_etaria       VARCHAR(20),                 -- '18-25', '26-35', etc.
    genero             VARCHAR(20),

    -- Campos de controle SCD (Slowly Changing Dimension)
    -- Tipo 2: mantém histórico de alterações
    dt_inicio          DATE            NOT NULL DEFAULT CURRENT_DATE,
    dt_fim             DATE,                        -- NULL = registro atual
    flag_atual         BOOLEAN         NOT NULL DEFAULT TRUE,

    -- Metadados de carga
    dt_carga           TIMESTAMP       NOT NULL DEFAULT NOW(),
    origem             VARCHAR(50)     NOT NULL DEFAULT 'OLTP_ECOMMERCE'
);

COMMENT ON TABLE dw.dim_clientes IS
    'Dimensão cliente com SCD Tipo 2 (mantém histórico de alterações).';
COMMENT ON COLUMN dw.dim_clientes.sk_cliente IS
    'Surrogate key gerada pelo DW. Independente do sistema de origem.';
COMMENT ON COLUMN dw.dim_clientes.nk_cliente_id IS
    'Natural key: cliente_id do sistema transacional (OLTP).';

-- =============================================================================
-- PARTE 3: DIMENSÃO PRODUTO (dim_produtos)
-- =============================================================================

CREATE TABLE IF NOT EXISTS dw.dim_produtos (
    sk_produto         SERIAL          PRIMARY KEY,
    nk_produto_id      INT             NOT NULL,
    nk_sku             VARCHAR(50),
    nome               VARCHAR(300)    NOT NULL,
    categoria          VARCHAR(100),
    subcategoria       VARCHAR(100),
    fornecedor         VARCHAR(200),
    faixa_preco        VARCHAR(20),                -- 'baixo', 'medio', 'alto', 'premium'
    preco_venda_atual  NUMERIC(12,2),
    flag_ativo         BOOLEAN         NOT NULL DEFAULT TRUE,
    dt_inicio          DATE            NOT NULL DEFAULT CURRENT_DATE,
    dt_fim             DATE,
    flag_atual         BOOLEAN         NOT NULL DEFAULT TRUE,
    dt_carga           TIMESTAMP       NOT NULL DEFAULT NOW()
);

-- =============================================================================
-- PARTE 4: DIMENSÃO CANAL DE VENDA (dim_canal)
-- =============================================================================

CREATE TABLE IF NOT EXISTS dw.dim_canal (
    sk_canal           SERIAL          PRIMARY KEY,
    codigo             VARCHAR(30)     NOT NULL UNIQUE,
    descricao          VARCHAR(100)    NOT NULL,
    tipo               VARCHAR(50),                -- 'digital', 'fisico', 'marketplace'
    flag_online        BOOLEAN         NOT NULL DEFAULT TRUE
);

INSERT INTO dw.dim_canal (codigo, descricao, tipo, flag_online) VALUES
    ('APP',         'Aplicativo Mobile',       'digital',     TRUE),
    ('SITE',        'Site Web',                'digital',     TRUE),
    ('MARKETPLACE', 'Marketplace Parceiro',    'marketplace', TRUE),
    ('LOJA_FISICA', 'Loja Física',             'fisico',      FALSE),
    ('TELEVENDAS',  'Central de Atendimento',  'fisico',      FALSE),
    ('DESCONHECIDO','Canal não identificado',  'outro',       FALSE)
ON CONFLICT DO NOTHING;

-- =============================================================================
-- PARTE 5: TABELA FATO — VENDAS (fato_vendas)
-- =============================================================================
-- A tabela fato armazena os EVENTOS/TRANSAÇÕES do negócio.
-- Contém: chaves estrangeiras para dimensões + métricas numéricas.
-- É a tabela MAIOR do DW (pode ter bilhões de linhas).
-- Deve ser FINA (poucas colunas, muitas linhas) e otimizada para leitura.

CREATE TABLE IF NOT EXISTS dw.fato_vendas (
    -- Chave primária da fato (geralmente bigserial para volumes altos)
    sk_venda           BIGSERIAL       PRIMARY KEY,

    -- Foreign keys para as dimensões (o contexto do evento)
    sk_data            INT             NOT NULL REFERENCES dw.dim_tempo(sk_data),
    sk_cliente         INT             NOT NULL REFERENCES dw.dim_clientes(sk_cliente),
    sk_produto         INT             NOT NULL REFERENCES dw.dim_produtos(sk_produto),
    sk_canal           INT             NOT NULL REFERENCES dw.dim_canal(sk_canal),

    -- Natural keys do sistema fonte (para rastreabilidade)
    nk_pedido_id       INT             NOT NULL,
    nk_item_id         INT,

    -- MÉTRICAS (as "medidas" que se somam, média, contam)
    quantidade         INT             NOT NULL CHECK (quantidade > 0),
    preco_unitario     NUMERIC(12,2)   NOT NULL,
    desconto_valor     NUMERIC(12,2)   NOT NULL DEFAULT 0,
    receita_bruta      NUMERIC(14,2)   NOT NULL,   -- qtd * preco_unitario
    receita_liquida    NUMERIC(14,2)   NOT NULL,   -- receita_bruta - desconto
    custo_produto      NUMERIC(12,2),               -- custo de aquisição
    margem_bruta       NUMERIC(14,2),               -- receita_liquida - custo
    frete_proporcional NUMERIC(10,2)   DEFAULT 0,  -- frete rateado por item

    -- Metadados de carga
    dt_carga           TIMESTAMP       NOT NULL DEFAULT NOW(),
    flag_estorno       BOOLEAN         NOT NULL DEFAULT FALSE
)
-- Particionamento por ano (melhora performance de queries históricas)
PARTITION BY RANGE (sk_data);

-- Cria partições por ano
CREATE TABLE IF NOT EXISTS dw.fato_vendas_2023 PARTITION OF dw.fato_vendas
    FOR VALUES FROM (20230101) TO (20240101);

CREATE TABLE IF NOT EXISTS dw.fato_vendas_2024 PARTITION OF dw.fato_vendas
    FOR VALUES FROM (20240101) TO (20250101);

CREATE TABLE IF NOT EXISTS dw.fato_vendas_2025 PARTITION OF dw.fato_vendas
    FOR VALUES FROM (20250101) TO (20260101);

COMMENT ON TABLE dw.fato_vendas IS
    'Fato vendas: granularidade de item de pedido. Particionada por ano.';

-- Índices na fato (FK columns para acelerar JOINs com dimensões)
CREATE INDEX IF NOT EXISTS idx_fato_vendas_data    ON dw.fato_vendas(sk_data);
CREATE INDEX IF NOT EXISTS idx_fato_vendas_cliente ON dw.fato_vendas(sk_cliente);
CREATE INDEX IF NOT EXISTS idx_fato_vendas_produto ON dw.fato_vendas(sk_produto);
CREATE INDEX IF NOT EXISTS idx_fato_vendas_pedido  ON dw.fato_vendas(nk_pedido_id);

-- =============================================================================
-- PARTE 6: CARGA DA TABELA FATO (ETL simplificado)
-- =============================================================================

INSERT INTO dw.fato_vendas (
    sk_data, sk_cliente, sk_produto, sk_canal,
    nk_pedido_id, nk_item_id,
    quantidade, preco_unitario, desconto_valor,
    receita_bruta, receita_liquida, custo_produto, margem_bruta
)
SELECT
    -- Lookup nas dimensões para obter as surrogate keys
    TO_CHAR(p.data_pedido, 'YYYYMMDD')::INT   AS sk_data,

    dc.sk_cliente,    -- busca surrogate key do cliente

    dp.sk_produto,    -- busca surrogate key do produto

    COALESCE(
        (SELECT sk_canal FROM dw.dim_canal WHERE codigo = UPPER(p.canal_venda)),
        (SELECT sk_canal FROM dw.dim_canal WHERE codigo = 'DESCONHECIDO')
    )                 AS sk_canal,

    -- Natural keys
    p.pedido_id       AS nk_pedido_id,
    ip.item_id        AS nk_item_id,

    -- Métricas
    ip.quantidade,
    ip.preco_unitario,
    ip.desconto_item  AS desconto_valor,
    ip.quantidade * ip.preco_unitario           AS receita_bruta,
    ip.subtotal                                  AS receita_liquida,
    prod.preco_custo                             AS custo_produto,
    ip.subtotal - COALESCE(prod.preco_custo * ip.quantidade, 0) AS margem_bruta

FROM       public.pedidos       p
INNER JOIN public.itens_pedido  ip   ON ip.pedido_id   = p.pedido_id
INNER JOIN public.produtos      prod ON prod.produto_id = ip.produto_id
INNER JOIN dw.dim_clientes      dc   ON dc.nk_cliente_id = p.cliente_id
                                     AND dc.flag_atual = TRUE
INNER JOIN dw.dim_produtos      dp   ON dp.nk_produto_id = ip.produto_id
                                     AND dp.flag_atual = TRUE
INNER JOIN dw.dim_tempo         dt   ON dt.data_completa = p.data_pedido::DATE

ON CONFLICT DO NOTHING;

-- =============================================================================
-- PARTE 7: CONSULTAS ANALÍTICAS NO STAR SCHEMA
-- =============================================================================

-- Receita por mês e canal
SELECT
    t.ano_mes,
    c.descricao    AS canal,
    SUM(f.receita_liquida)      AS receita_total,
    COUNT(DISTINCT f.nk_pedido_id) AS qtd_pedidos,
    AVG(f.receita_liquida)      AS ticket_medio
FROM       dw.fato_vendas  f
INNER JOIN dw.dim_tempo    t ON t.sk_data  = f.sk_data
INNER JOIN dw.dim_canal    c ON c.sk_canal = f.sk_canal
WHERE t.ano = 2024
GROUP BY t.ano_mes, c.descricao
ORDER BY t.ano_mes, receita_total DESC;

-- Top 10 produtos por receita no ano
SELECT
    p.nome          AS produto,
    p.categoria,
    SUM(f.quantidade)        AS unidades_vendidas,
    SUM(f.receita_liquida)   AS receita_total,
    SUM(f.margem_bruta)      AS margem_total,
    ROUND(100.0 * SUM(f.margem_bruta) / NULLIF(SUM(f.receita_liquida), 0), 2) AS margem_pct
FROM       dw.fato_vendas   f
INNER JOIN dw.dim_produtos  p ON p.sk_produto = f.sk_produto
INNER JOIN dw.dim_tempo     t ON t.sk_data    = f.sk_data
WHERE t.ano = 2024
GROUP BY p.nome, p.categoria
ORDER BY receita_total DESC
LIMIT 10;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ Conceitos: fato, dimensão, surrogate key, natural key
-- ✓ Dimensão tempo completa com geração automática
-- ✓ Dimensão cliente com SCD Tipo 2
-- ✓ Dimensão produto e canal
-- ✓ Tabela fato: estrutura, métricas, particionamento
-- ✓ ETL de carga na fato com lookup de SKs nas dimensões
-- ✓ Consultas analíticas no Star Schema
-- =============================================================================
-- Próximo arquivo: 03_scd_tipo1_tipo2.sql — ver módulo 07
-- =============================================================================
