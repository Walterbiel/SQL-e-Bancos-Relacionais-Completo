-- =============================================================================
-- MÓDULO 06 — ETL COM SQL
-- ARQUIVO: 04_pipeline_completo.sql
-- TEMA: Pipeline ETL completo — Extract, Transform, Load
-- =============================================================================
-- ETL = Extract (Extração) → Transform (Transformação) → Load (Carga)
--
-- Este script implementa um pipeline completo de ETL usando apenas SQL:
-- 1. Extração: dados de OLTP para camada RAW
-- 2. Transformação: limpeza, padronização e enriquecimento na STAGING
-- 3. Carga: dados prontos para o Data Warehouse (DW)
-- 4. Validação: verifica qualidade antes de concluir
-- 5. Log: registra execução do pipeline
-- =============================================================================

-- =============================================================================
-- PARTE 0: TABELA DE CONTROLE DO PIPELINE
-- =============================================================================

CREATE TABLE IF NOT EXISTS util.pipeline_execucoes (
    execucao_id     BIGSERIAL   PRIMARY KEY,
    pipeline_nome   VARCHAR(100) NOT NULL,
    etapa           VARCHAR(50)  NOT NULL,
    status          VARCHAR(20)  NOT NULL DEFAULT 'iniciado',
                    -- iniciado, em_progresso, concluido, erro
    data_ref        DATE,                   -- data de referência dos dados
    linhas_extraidas INT,
    linhas_transformadas INT,
    linhas_carregadas INT,
    linhas_rejeitadas INT,
    mensagem        TEXT,
    iniciado_em     TIMESTAMP   NOT NULL DEFAULT NOW(),
    concluido_em    TIMESTAMP
);

COMMENT ON TABLE util.pipeline_execucoes IS
    'Log de execuções dos pipelines ETL — rastreabilidade de cada carga.';

-- =============================================================================
-- ETAPA 1: EXTRAÇÃO (Extract)
-- =============================================================================
-- Objetivo: copiar dados BRUTOS do OLTP para a camada RAW, sem transformação.
-- A camada RAW deve ser idempotente: posso re-executar sem duplicar dados.

-- Cria tabela RAW para pedidos (espelho da produção)
CREATE TABLE IF NOT EXISTS raw.pedidos_raw (
    -- Mesmas colunas do OLTP + campos de controle ETL
    pedido_id       INT,
    cliente_id      INT,
    status_id       INT,
    data_pedido     TIMESTAMP,
    valor_subtotal  NUMERIC(14,2),
    desconto        NUMERIC(14,2),
    valor_frete     NUMERIC(10,2),
    valor_total     NUMERIC(14,2),
    canal_venda     VARCHAR(50),
    -- Campos de controle (não existem na fonte)
    _extraido_em    TIMESTAMP   NOT NULL DEFAULT NOW(),
    _data_ref       DATE        NOT NULL,               -- dia em que foi extraído
    _origem         VARCHAR(50) NOT NULL DEFAULT 'oltp_ecommerce'
);

-- Extração incremental: apenas registros novos/alterados desde ontem
DO $$
DECLARE
    v_data_ref    DATE := CURRENT_DATE - 1;   -- data de referência = ontem
    v_execucao_id BIGINT;
    v_extraidos   INT;
BEGIN
    -- Registra início da execução
    INSERT INTO util.pipeline_execucoes (pipeline_nome, etapa, data_ref, status)
    VALUES ('etl_pedidos', 'extracao', v_data_ref, 'em_progresso')
    RETURNING execucao_id INTO v_execucao_id;

    -- Remove dados de ontem se existirem (idempotência: reprocessável)
    DELETE FROM raw.pedidos_raw WHERE _data_ref = v_data_ref;

    -- Extrai pedidos alterados ou criados ontem
    INSERT INTO raw.pedidos_raw (
        pedido_id, cliente_id, status_id, data_pedido,
        valor_subtotal, desconto, valor_frete, valor_total, canal_venda,
        _data_ref
    )
    SELECT
        pedido_id, cliente_id, status_id, data_pedido,
        valor_subtotal, desconto, valor_frete, valor_total, canal_venda,
        v_data_ref
    FROM public.pedidos
    WHERE data_pedido::DATE = v_data_ref         -- pedidos de ontem
       OR (                                       -- OU pedidos anteriores que mudaram ontem
           data_pedido::DATE < v_data_ref
           -- Na prática: use coluna 'atualizado_em' aqui
       );

    GET DIAGNOSTICS v_extraidos = ROW_COUNT;

    -- Atualiza log com resultado
    UPDATE util.pipeline_execucoes
    SET    status = 'concluido',
           linhas_extraidas = v_extraidos,
           concluido_em = NOW()
    WHERE  execucao_id = v_execucao_id;

    RAISE NOTICE '[EXTRAÇÃO] % registros extraídos para %', v_extraidos, v_data_ref;
END;
$$;

-- =============================================================================
-- ETAPA 2: TRANSFORMAÇÃO (Transform)
-- =============================================================================
-- Objetivo: limpar, padronizar, enriquecer e validar os dados da camada RAW.

CREATE TABLE IF NOT EXISTS staging.pedidos_staging (
    pedido_id           INT         NOT NULL,
    cliente_id          INT         NOT NULL,
    status_codigo       VARCHAR(30) NOT NULL,
    data_pedido         DATE        NOT NULL,
    hora_pedido         TIME        NOT NULL,
    ano                 SMALLINT    NOT NULL,
    mes                 SMALLINT    NOT NULL,
    dia_semana          SMALLINT    NOT NULL,
    flag_fim_semana     BOOLEAN     NOT NULL,
    valor_subtotal      NUMERIC(14,2),
    desconto            NUMERIC(14,2),
    valor_frete         NUMERIC(10,2),
    valor_total         NUMERIC(14,2),
    canal_venda         VARCHAR(50),
    canal_normalizado   VARCHAR(50),             -- canal padronizado
    flag_valido         BOOLEAN     NOT NULL DEFAULT TRUE,  -- passou na validação?
    motivo_rejeicao     TEXT,                    -- por que foi rejeitado?
    _data_ref           DATE        NOT NULL,
    _transformado_em    TIMESTAMP   NOT NULL DEFAULT NOW()
);

DO $$
DECLARE
    v_data_ref        DATE := CURRENT_DATE - 1;
    v_execucao_id     BIGINT;
    v_transformados   INT;
    v_rejeitados      INT;
BEGIN
    INSERT INTO util.pipeline_execucoes (pipeline_nome, etapa, data_ref, status)
    VALUES ('etl_pedidos', 'transformacao', v_data_ref, 'em_progresso')
    RETURNING execucao_id INTO v_execucao_id;

    -- Limpa staging para reprocessamento (idempotência)
    DELETE FROM staging.pedidos_staging WHERE _data_ref = v_data_ref;

    -- Transforma: enriquece + valida + padroniza
    INSERT INTO staging.pedidos_staging (
        pedido_id, cliente_id, status_codigo,
        data_pedido, hora_pedido, ano, mes, dia_semana, flag_fim_semana,
        valor_subtotal, desconto, valor_frete, valor_total,
        canal_venda, canal_normalizado,
        flag_valido, motivo_rejeicao, _data_ref
    )
    SELECT
        r.pedido_id,
        r.cliente_id,
        COALESCE(sp.codigo, 'DESCONHECIDO') AS status_codigo,

        -- Extração de componentes de data/hora
        r.data_pedido::DATE                  AS data_pedido,
        r.data_pedido::TIME                  AS hora_pedido,
        EXTRACT(YEAR  FROM r.data_pedido)::SMALLINT AS ano,
        EXTRACT(MONTH FROM r.data_pedido)::SMALLINT AS mes,
        EXTRACT(DOW   FROM r.data_pedido)::SMALLINT AS dia_semana,
        EXTRACT(DOW   FROM r.data_pedido) IN (0, 6) AS flag_fim_semana,

        -- Valores financeiros (COALESCE para NULLs)
        COALESCE(r.valor_subtotal, 0),
        COALESCE(r.desconto, 0),
        COALESCE(r.valor_frete, 0),
        COALESCE(r.valor_total, 0),

        -- Canal original
        r.canal_venda,

        -- Canal normalizado (padroniza variações de nome)
        CASE UPPER(TRIM(COALESCE(r.canal_venda, '')))
            WHEN 'APP'          THEN 'app'
            WHEN 'APLICATIVO'   THEN 'app'
            WHEN 'SITE'         THEN 'site'
            WHEN 'WEB'          THEN 'site'
            WHEN 'LOJA'         THEN 'loja_fisica'
            WHEN 'LOJA_FISICA'  THEN 'loja_fisica'
            WHEN 'MARKETPLACE'  THEN 'marketplace'
            WHEN 'MKTPLACE'     THEN 'marketplace'
            ELSE 'desconhecido'
        END AS canal_normalizado,

        -- Validação de qualidade (TRUE = válido, FALSE = rejeitado)
        CASE
            WHEN r.pedido_id  IS NULL       THEN FALSE
            WHEN r.cliente_id IS NULL       THEN FALSE
            WHEN r.valor_total < 0          THEN FALSE
            WHEN r.data_pedido IS NULL      THEN FALSE
            WHEN NOT EXISTS (SELECT 1 FROM public.clientes WHERE cliente_id = r.cliente_id)
                                            THEN FALSE
            ELSE                                 TRUE
        END AS flag_valido,

        -- Motivo da rejeição (para debugging)
        CASE
            WHEN r.pedido_id  IS NULL  THEN 'pedido_id nulo'
            WHEN r.cliente_id IS NULL  THEN 'cliente_id nulo'
            WHEN r.valor_total < 0     THEN 'valor_total negativo: ' || r.valor_total
            WHEN r.data_pedido IS NULL THEN 'data_pedido nula'
            WHEN NOT EXISTS (SELECT 1 FROM public.clientes WHERE cliente_id = r.cliente_id)
                                       THEN 'cliente_id ' || r.cliente_id || ' não existe'
            ELSE NULL
        END AS motivo_rejeicao,

        v_data_ref AS _data_ref

    FROM       raw.pedidos_raw          r
    LEFT JOIN  public.status_pedido     sp ON sp.status_id = r.status_id
    WHERE      r._data_ref = v_data_ref;

    -- Conta válidos e rejeitados
    SELECT
        COUNT(*) FILTER (WHERE flag_valido = TRUE),
        COUNT(*) FILTER (WHERE flag_valido = FALSE)
    INTO v_transformados, v_rejeitados
    FROM staging.pedidos_staging
    WHERE _data_ref = v_data_ref;

    UPDATE util.pipeline_execucoes
    SET    status = 'concluido',
           linhas_transformadas = v_transformados,
           linhas_rejeitadas    = v_rejeitados,
           concluido_em = NOW(),
           mensagem = FORMAT('%s válidos, %s rejeitados', v_transformados, v_rejeitados)
    WHERE  execucao_id = v_execucao_id;

    RAISE NOTICE '[TRANSFORMAÇÃO] Válidos: %, Rejeitados: %', v_transformados, v_rejeitados;
END;
$$;

-- =============================================================================
-- ETAPA 3: CARGA (Load)
-- =============================================================================
-- Objetivo: carregar dados validados da STAGING para o DW.
-- Usa MERGE/UPSERT para ser idempotente (reprocessável sem duplicatas).

DO $$
DECLARE
    v_data_ref    DATE := CURRENT_DATE - 1;
    v_execucao_id BIGINT;
    v_carregados  INT;
BEGIN
    INSERT INTO util.pipeline_execucoes (pipeline_nome, etapa, data_ref, status)
    VALUES ('etl_pedidos', 'carga_dw', v_data_ref, 'em_progresso')
    RETURNING execucao_id INTO v_execucao_id;

    -- Carrega apenas registros válidos no DW
    INSERT INTO dw.fato_vendas (
        sk_data, sk_cliente, sk_produto, sk_canal,
        nk_pedido_id, quantidade, preco_unitario,
        desconto_valor, receita_bruta, receita_liquida
    )
    SELECT
        TO_CHAR(s.data_pedido, 'YYYYMMDD')::INT   AS sk_data,
        COALESCE(dc.sk_cliente, -1)                AS sk_cliente,    -- -1 = desconhecido
        COALESCE(dp.sk_produto, -1)                AS sk_produto,
        COALESCE(dcan.sk_canal, -1)                AS sk_canal,
        s.pedido_id                                AS nk_pedido_id,
        ip.quantidade,
        ip.preco_unitario,
        ip.desconto_item                           AS desconto_valor,
        ip.quantidade * ip.preco_unitario          AS receita_bruta,
        ip.subtotal                                AS receita_liquida
    FROM       staging.pedidos_staging   s
    INNER JOIN public.itens_pedido       ip   ON ip.pedido_id   = s.pedido_id
    LEFT JOIN  dw.dim_clientes           dc   ON dc.nk_cliente_id = s.cliente_id
                                              AND dc.flag_atual = TRUE
    LEFT JOIN  dw.dim_produtos           dp   ON dp.nk_produto_id = ip.produto_id
                                              AND dp.flag_atual = TRUE
    LEFT JOIN  dw.dim_canal              dcan ON dcan.codigo = s.canal_normalizado
    WHERE      s._data_ref = v_data_ref
      AND      s.flag_valido = TRUE
    ON CONFLICT DO NOTHING;     -- evita duplicatas em reprocessamento

    GET DIAGNOSTICS v_carregados = ROW_COUNT;

    UPDATE util.pipeline_execucoes
    SET    status = 'concluido',
           linhas_carregadas = v_carregados,
           concluido_em = NOW()
    WHERE  execucao_id = v_execucao_id;

    RAISE NOTICE '[CARGA] % linhas carregadas no DW para %', v_carregados, v_data_ref;
END;
$$;

-- =============================================================================
-- ETAPA 4: VALIDAÇÃO PÓS-CARGA
-- =============================================================================

-- Reconciliação: conta na fonte vs. na staging vs. no DW
SELECT
    'RAW'     AS camada, COUNT(*) AS total
    FROM raw.pedidos_raw     WHERE _data_ref = CURRENT_DATE - 1
UNION ALL
SELECT
    'STAGING (válidos)', COUNT(*)
    FROM staging.pedidos_staging WHERE _data_ref = CURRENT_DATE - 1 AND flag_valido = TRUE
UNION ALL
SELECT
    'STAGING (rejeitados)', COUNT(*)
    FROM staging.pedidos_staging WHERE _data_ref = CURRENT_DATE - 1 AND flag_valido = FALSE
UNION ALL
SELECT
    'DW (fato_vendas)',  COUNT(DISTINCT nk_pedido_id)
    FROM dw.fato_vendas;

-- Relatório de registros rejeitados (para investigação)
SELECT
    motivo_rejeicao,
    COUNT(*) AS total
FROM staging.pedidos_staging
WHERE _data_ref = CURRENT_DATE - 1
  AND flag_valido = FALSE
GROUP BY motivo_rejeicao
ORDER BY total DESC;

-- =============================================================================
-- ETAPA 5: RELATÓRIO DO PIPELINE
-- =============================================================================

SELECT
    pipeline_nome,
    etapa,
    data_ref,
    status,
    linhas_extraidas      AS extraidas,
    linhas_transformadas  AS validas,
    linhas_rejeitadas     AS rejeitadas,
    linhas_carregadas     AS carregadas,
    EXTRACT(EPOCH FROM (concluido_em - iniciado_em))::INT AS duracao_seg,
    mensagem
FROM util.pipeline_execucoes
ORDER BY execucao_id DESC
LIMIT 20;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ Arquitetura de 3 camadas: RAW → STAGING → DW
-- ✓ Idempotência: pipeline reprocessável sem duplicar dados
-- ✓ Extração incremental (delta load por data de referência)
-- ✓ Transformação: limpeza, padronização, normalização, CASE para mapeamento
-- ✓ Validação de qualidade: flag_valido + motivo_rejeicao
-- ✓ Carga com UPSERT (ON CONFLICT DO NOTHING)
-- ✓ Log de execução para rastreabilidade
-- ✓ Reconciliação pós-carga (conta nas 3 camadas)
-- =============================================================================
