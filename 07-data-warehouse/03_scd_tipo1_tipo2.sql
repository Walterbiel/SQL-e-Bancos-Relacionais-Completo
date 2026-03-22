-- =============================================================================
-- MÓDULO 07 — DATA WAREHOUSE
-- ARQUIVO: 03_scd_tipo1_tipo2.sql
-- TEMA: SCD — Slowly Changing Dimensions (Dimensões que Mudam Lentamente)
-- =============================================================================
-- SCD resolve a questão: "como tratar quando um atributo de dimensão muda?"
-- Ex: cliente muda de cidade, produto muda de categoria, funcionário muda de cargo.
--
-- Tipos principais:
--   → SCD Tipo 0: nunca muda (dados históricos fixos)
--   → SCD Tipo 1: SOBRESCREVE (sem histórico)
--   → SCD Tipo 2: mantém HISTÓRICO com nova linha
--   → SCD Tipo 3: mantém VALOR ATUAL e ANTERIOR na mesma linha
--   → SCD Tipo 4: tabela de histórico separada
--   → SCD Tipo 6: combinação de 1+2+3
-- =============================================================================

-- =============================================================================
-- PARTE 1: SCD TIPO 0 — nunca atualiza (dados imutáveis)
-- =============================================================================
-- Exemplo: data de nascimento, CPF, data de criação.
-- Esses campos nunca devem ser sobrescritos.
-- Garante-se com NOT NULL + sem UPDATE nas colunas críticas.

CREATE TABLE IF NOT EXISTS dw.dim_clientes_scd0 (
    sk_cliente         SERIAL    PRIMARY KEY,
    nk_cliente_id      INT       NOT NULL UNIQUE,
    nome               VARCHAR(200),
    cpf                CHAR(11)  NOT NULL,    -- nunca muda
    data_nascimento    DATE      NOT NULL,     -- nunca muda
    email              VARCHAR(254)            -- pode mudar (SCD1 neste campo)
);

-- =============================================================================
-- PARTE 2: SCD TIPO 1 — sobrescreve o valor (sem histórico)
-- =============================================================================
-- Uso: quando não precisa de histórico (ex: correção de erro, normalização)
-- Vantagem: tabela pequena e simples
-- Desvantagem: perde o histórico (relatórios históricos podem mudar!)

-- Tabela SCD Tipo 1
CREATE TABLE IF NOT EXISTS dw.dim_clientes_scd1 (
    sk_cliente         SERIAL    PRIMARY KEY,
    nk_cliente_id      INT       NOT NULL UNIQUE,
    nome               VARCHAR(200),
    email              VARCHAR(254),
    uf                 CHAR(2),
    cidade             VARCHAR(100),
    nivel_fidelidade   VARCHAR(20),
    dt_carga           TIMESTAMP NOT NULL DEFAULT NOW()
);

-- Carga SCD Tipo 1: UPSERT simples (sobrescreve tudo)
INSERT INTO dw.dim_clientes_scd1 (nk_cliente_id, nome, email, uf, cidade, nivel_fidelidade)
SELECT
    cliente_id, nome, email, uf, cidade, nivel_fidelidade
FROM public.clientes
WHERE ativo = TRUE

ON CONFLICT (nk_cliente_id)
DO UPDATE SET
    nome             = EXCLUDED.nome,
    email            = EXCLUDED.email,
    uf               = EXCLUDED.uf,
    cidade           = EXCLUDED.cidade,
    nivel_fidelidade = EXCLUDED.nivel_fidelidade,
    dt_carga         = NOW()
WHERE
    dw.dim_clientes_scd1.nome             IS DISTINCT FROM EXCLUDED.nome
    OR dw.dim_clientes_scd1.uf            IS DISTINCT FROM EXCLUDED.uf
    OR dw.dim_clientes_scd1.nivel_fidelidade IS DISTINCT FROM EXCLUDED.nivel_fidelidade;

-- =============================================================================
-- PARTE 3: SCD TIPO 2 — mantém histórico completo com nova linha
-- =============================================================================
-- Cada vez que um atributo muda:
--   → A linha atual recebe dt_fim = CURRENT_DATE - 1 e flag_atual = FALSE
--   → Uma nova linha é inserida com dt_inicio = CURRENT_DATE e flag_atual = TRUE
-- A tabela fato SEMPRE aponta para a surrogate key do momento da venda.
-- Assim, relatórios históricos mostram a informação correta DO PASSADO.

CREATE TABLE IF NOT EXISTS dw.dim_clientes_scd2 (
    -- Surrogate key: nova linha = nova SK (mesmo para o mesmo cliente)
    sk_cliente         SERIAL      PRIMARY KEY,
    nk_cliente_id      INT         NOT NULL,     -- mesma para todas as versões do cliente
    -- Atributos da dimensão
    nome               VARCHAR(200),
    email              VARCHAR(254),
    uf                 CHAR(2),
    cidade             VARCHAR(100),
    nivel_fidelidade   VARCHAR(20),
    -- Controles SCD Tipo 2
    dt_inicio          DATE        NOT NULL DEFAULT CURRENT_DATE,
    dt_fim             DATE,        -- NULL = registro vigente (atual)
    flag_atual         BOOLEAN     NOT NULL DEFAULT TRUE,
    -- Metadados
    versao             SMALLINT    NOT NULL DEFAULT 1,   -- 1a versão, 2a versão...
    dt_carga           TIMESTAMP   NOT NULL DEFAULT NOW()
);

-- Índices para SCD Tipo 2
CREATE INDEX IF NOT EXISTS idx_dim_cli_scd2_nk
    ON dw.dim_clientes_scd2(nk_cliente_id, flag_atual);

CREATE UNIQUE INDEX IF NOT EXISTS idx_dim_cli_scd2_atual
    ON dw.dim_clientes_scd2(nk_cliente_id)
    WHERE flag_atual = TRUE;   -- garante apenas 1 registro atual por cliente

COMMENT ON TABLE dw.dim_clientes_scd2 IS
    'Dimensão cliente com SCD Tipo 2. Mantém histórico completo de alterações.';

-- Procedure de carga SCD Tipo 2
CREATE OR REPLACE PROCEDURE util.sp_scd2_clientes()
LANGUAGE plpgsql
AS $$
DECLARE
    v_expirados  INT := 0;
    v_inseridos  INT := 0;
BEGIN

    -- PASSO 1: Expira registros que mudaram
    -- Compara atributos rastreados do OLTP com os do DW
    UPDATE dw.dim_clientes_scd2 dw_cli
    SET
        dt_fim     = CURRENT_DATE - 1,   -- expira ontem
        flag_atual = FALSE
    FROM public.clientes src
    WHERE dw_cli.nk_cliente_id = src.cliente_id
      AND dw_cli.flag_atual    = TRUE     -- só o registro vigente
      AND src.ativo            = TRUE
      -- Detecta mudanças nos atributos rastreados
      AND (
          dw_cli.nome             IS DISTINCT FROM src.nome
          OR dw_cli.uf            IS DISTINCT FROM src.uf
          OR dw_cli.cidade        IS DISTINCT FROM src.cidade
          OR dw_cli.nivel_fidelidade IS DISTINCT FROM src.nivel_fidelidade
      );

    GET DIAGNOSTICS v_expirados = ROW_COUNT;

    -- PASSO 2: Insere nova versão dos registros que mudaram
    -- E insere clientes completamente novos
    INSERT INTO dw.dim_clientes_scd2 (
        nk_cliente_id, nome, email, uf, cidade, nivel_fidelidade,
        dt_inicio, dt_fim, flag_atual, versao
    )
    SELECT
        src.cliente_id,
        src.nome,
        src.email,
        src.uf,
        src.cidade,
        src.nivel_fidelidade,
        CURRENT_DATE    AS dt_inicio,
        NULL            AS dt_fim,       -- ainda vigente
        TRUE            AS flag_atual,
        -- Incrementa versão (nova versão = versão anterior + 1)
        COALESCE(
            (SELECT MAX(versao) + 1 FROM dw.dim_clientes_scd2 WHERE nk_cliente_id = src.cliente_id),
            1
        ) AS versao
    FROM public.clientes src
    -- Clientes que não existem no DW (novos)
    WHERE NOT EXISTS (
        SELECT 1 FROM dw.dim_clientes_scd2
        WHERE nk_cliente_id = src.cliente_id AND flag_atual = TRUE
    )
    AND src.ativo = TRUE

    UNION ALL

    -- Clientes que foram expirados no PASSO 1 (nova versão)
    SELECT
        src.cliente_id,
        src.nome, src.email, src.uf, src.cidade, src.nivel_fidelidade,
        CURRENT_DATE, NULL, TRUE,
        COALESCE(
            (SELECT MAX(versao) + 1 FROM dw.dim_clientes_scd2 WHERE nk_cliente_id = src.cliente_id),
            1
        )
    FROM public.clientes src
    WHERE EXISTS (
        -- Foi expirado hoje (dt_fim = ontem)
        SELECT 1 FROM dw.dim_clientes_scd2
        WHERE nk_cliente_id = src.cliente_id
          AND dt_fim = CURRENT_DATE - 1
          AND flag_atual = FALSE
    )
    AND src.ativo = TRUE;

    GET DIAGNOSTICS v_inseridos = ROW_COUNT;

    RAISE NOTICE 'SCD2 Clientes — Expirados: %, Inseridos: %', v_expirados, v_inseridos;
    COMMIT;
END;
$$;

CALL util.sp_scd2_clientes();

-- =============================================================================
-- PARTE 4: CONSULTANDO DADOS HISTÓRICOS COM SCD TIPO 2
-- =============================================================================

-- Estado dos clientes em uma data específica (time travel)
SELECT *
FROM dw.dim_clientes_scd2
WHERE nk_cliente_id = 1
  AND dt_inicio <= '2023-06-01'                           -- data de referência
  AND (dt_fim IS NULL OR dt_fim >= '2023-06-01')          -- ainda vigente naquela data
ORDER BY dt_inicio;

-- Histórico completo de alterações de um cliente
SELECT
    sk_cliente,
    nome,
    uf,
    nivel_fidelidade,
    dt_inicio,
    COALESCE(dt_fim::TEXT, 'atual') AS valido_ate,
    versao
FROM dw.dim_clientes_scd2
WHERE nk_cliente_id = 1
ORDER BY versao;

-- =============================================================================
-- PARTE 5: SCD TIPO 3 — guarda valor atual e anterior na mesma linha
-- =============================================================================
-- Vantagem: tabela simples, sem linhas duplicadas
-- Desvantagem: só guarda 1 mudança histórica (não o histórico completo)
-- Uso: quando só importa a mudança imediatamente anterior

CREATE TABLE IF NOT EXISTS dw.dim_clientes_scd3 (
    sk_cliente             SERIAL    PRIMARY KEY,
    nk_cliente_id          INT       NOT NULL UNIQUE,
    -- Atributo com histórico de 1 nível
    uf_atual               CHAR(2),
    uf_anterior            CHAR(2),                -- valor anterior à última mudança
    dt_mudanca_uf          DATE,                   -- quando mudou de UF
    nivel_fidelidade_atual VARCHAR(20),
    nivel_fidelidade_anterior VARCHAR(20),
    dt_mudanca_nivel       DATE,
    -- Atributos sem histórico (SCD1 embutido)
    nome                   VARCHAR(200),
    email                  VARCHAR(254),
    dt_carga               TIMESTAMP NOT NULL DEFAULT NOW()
);

-- Carga SCD Tipo 3:
INSERT INTO dw.dim_clientes_scd3 (
    nk_cliente_id, uf_atual, nivel_fidelidade_atual, nome, email
)
SELECT cliente_id, uf, nivel_fidelidade, nome, email
FROM   public.clientes WHERE ativo = TRUE
ON CONFLICT (nk_cliente_id)
DO UPDATE SET
    -- Guarda o valor ANTERIOR antes de sobrescrever
    uf_anterior              = dw.dim_clientes_scd3.uf_atual,
    dt_mudanca_uf            = CASE
                                 WHEN dw.dim_clientes_scd3.uf_atual IS DISTINCT FROM EXCLUDED.uf_atual
                                 THEN CURRENT_DATE ELSE dw.dim_clientes_scd3.dt_mudanca_uf
                               END,
    uf_atual                 = EXCLUDED.uf_atual,

    nivel_fidelidade_anterior = dw.dim_clientes_scd3.nivel_fidelidade_atual,
    dt_mudanca_nivel          = CASE
                                  WHEN dw.dim_clientes_scd3.nivel_fidelidade_atual IS DISTINCT FROM EXCLUDED.nivel_fidelidade_atual
                                  THEN CURRENT_DATE ELSE dw.dim_clientes_scd3.dt_mudanca_nivel
                                END,
    nivel_fidelidade_atual    = EXCLUDED.nivel_fidelidade_atual,

    nome                      = EXCLUDED.nome,
    email                     = EXCLUDED.email,
    dt_carga                  = NOW();

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ SCD Tipo 0: atributos imutáveis (CPF, data de nascimento)
-- ✓ SCD Tipo 1: sobrescreve sem histórico (simples e rápido)
-- ✓ SCD Tipo 2: histórico completo com nova linha por versão
--   - dt_inicio, dt_fim, flag_atual, versao
--   - Time travel: consulta o estado em qualquer data
--   - Procedure de carga: expira + insere nova versão
-- ✓ SCD Tipo 3: atributo atual + imediatamente anterior na mesma linha
-- ✓ Quando usar cada tipo em projetos reais
-- =============================================================================
