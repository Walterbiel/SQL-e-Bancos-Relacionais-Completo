-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 04_merge.sql
-- TEMA: DML — MERGE (UPSERT avançado) e padrões de sincronização
-- =============================================================================
-- MERGE = combina INSERT + UPDATE + DELETE em uma única instrução.
-- É o comando mais poderoso para sincronização de dados entre tabelas.
-- Suporte:
--   → SQL:2003 padrão: MERGE INTO ... USING ... ON ... WHEN ...
--   → PostgreSQL 15+: MERGE nativo
--   → MySQL: INSERT ... ON DUPLICATE KEY UPDATE
--   → SQL Server / Oracle: MERGE (suporte completo)
--   → PostgreSQL < 15: INSERT ... ON CONFLICT (UPSERT parcial)
-- =============================================================================

-- =============================================================================
-- PARTE 1: MERGE PADRÃO SQL (PostgreSQL 15+ / SQL Server / Oracle)
-- =============================================================================

-- Cenário: sincronizar tabela de produtos com dados vindos de um sistema externo
-- Tabela fonte (staging) contém dados novos/atualizados
CREATE TABLE IF NOT EXISTS staging.produtos_entrada (
    sku            VARCHAR(50) PRIMARY KEY,
    nome           VARCHAR(300),
    preco_venda    NUMERIC(12,2),
    estoque_atual  INT,
    ativo          BOOLEAN DEFAULT TRUE,
    carregado_em   TIMESTAMP DEFAULT NOW()
);

-- Dados de exemplo na staging (simulando dados vindos de um sistema externo)
INSERT INTO staging.produtos_entrada (sku, nome, preco_venda, estoque_atual)
VALUES
    ('SKU-001', 'Notebook Profissional 16GB', 3299.90, 15),  -- produto existente (atualiza)
    ('SKU-002', 'Mouse Sem Fio Ergonômico',    89.90, 200),  -- produto existente (atualiza)
    ('SKU-999', 'Teclado Mecânico RGB',        299.90,  50); -- produto NOVO (insere)

-- MERGE: sincroniza public.produtos com staging.produtos_entrada
MERGE INTO public.produtos AS destino           -- tabela de destino (target)
USING staging.produtos_entrada AS origem        -- tabela de origem (source)
ON destino.sku = origem.sku                     -- condição de match (chave de negócio)

-- Quando encontrou correspondência E os dados são diferentes → atualiza
WHEN MATCHED AND (
    destino.preco_venda   <> origem.preco_venda
    OR destino.estoque_atual <> origem.estoque_atual
    OR destino.nome       <> origem.nome
) THEN
    UPDATE SET
        nome           = origem.nome,
        preco_venda    = origem.preco_venda,
        estoque_atual  = origem.estoque_atual,
        atualizado_em  = NOW()

-- Quando encontrou correspondência E os dados são IGUAIS → não faz nada
WHEN MATCHED THEN
    DO NOTHING

-- Quando NÃO encontrou correspondência → insere novo registro
WHEN NOT MATCHED THEN
    INSERT (nome, sku, categoria_id, preco_venda, estoque_atual, criado_em)
    VALUES (
        origem.nome,
        origem.sku,
        1,                    -- categoria padrão (Eletrônicos)
        origem.preco_venda,
        origem.estoque_atual,
        NOW()
    );

-- =============================================================================
-- PARTE 2: MERGE COM DELETE (quando o registro sumiu da origem)
-- =============================================================================
-- Remove registros que existem no destino mas não existem mais na origem
-- (soft delete: marca como inativo)

MERGE INTO public.produtos AS destino
USING staging.produtos_entrada AS origem
ON destino.sku = origem.sku

WHEN MATCHED THEN
    UPDATE SET
        preco_venda   = origem.preco_venda,
        atualizado_em = NOW()

WHEN NOT MATCHED BY SOURCE AND destino.ativo = TRUE THEN
    -- Produto saiu da origem → inativa no destino (soft delete)
    UPDATE SET
        ativo         = FALSE,
        atualizado_em = NOW()

WHEN NOT MATCHED BY TARGET THEN
    INSERT (nome, sku, categoria_id, preco_venda, criado_em)
    VALUES (origem.nome, origem.sku, 1, origem.preco_venda, NOW());

-- =============================================================================
-- PARTE 3: UPSERT com INSERT ... ON CONFLICT (PostgreSQL < 15 / MySQL)
-- =============================================================================
-- Para versões mais antigas do PostgreSQL que não têm MERGE nativo.

-- Equivalente ao MERGE para sincronização simples:
INSERT INTO public.produtos (sku, nome, categoria_id, preco_venda, estoque_atual)
SELECT
    sku,
    nome,
    1 AS categoria_id,
    preco_venda,
    estoque_atual
FROM staging.produtos_entrada

ON CONFLICT (sku)         -- conflito na coluna UNIQUE (sku)
DO UPDATE SET
    nome          = EXCLUDED.nome,
    preco_venda   = EXCLUDED.preco_venda,
    estoque_atual = EXCLUDED.estoque_atual,
    atualizado_em = NOW()
-- WHERE: evita "phantom updates" (atualiza só se algo mudou)
WHERE
    public.produtos.preco_venda   IS DISTINCT FROM EXCLUDED.preco_venda
    OR public.produtos.nome       IS DISTINCT FROM EXCLUDED.nome
    OR public.produtos.estoque_atual IS DISTINCT FROM EXCLUDED.estoque_atual;

-- =============================================================================
-- PARTE 4: PADRÃO ETL COM MERGE — CARGA INCREMENTAL
-- =============================================================================
-- Pipeline completo de carga incremental usando MERGE.
-- Usado diariamente para sincronizar dados de sistemas OLTP com o DW.

-- Passo 1: Carrega dados novos na staging (simulado aqui com INSERT)
TRUNCATE TABLE staging.produtos_entrada;

INSERT INTO staging.produtos_entrada (sku, nome, preco_venda, estoque_atual)
SELECT sku, nome, preco_venda * 0.95, estoque_atual  -- preços com 5% de desconto
FROM   public.produtos
WHERE  atualizado_em >= NOW() - INTERVAL '1 day';    -- apenas alterados hoje

-- Passo 2: Merge na tabela destino
-- (mesmo padrão da PARTE 1)

-- Passo 3: Registra auditoria da carga
INSERT INTO public.log_pedidos (pedido_id, status_anterior, status_novo, observacao, alterado_em)
SELECT
    0,       -- pedido_id fictício para indicar log de sistema
    NULL,
    0,
    FORMAT('Carga incremental executada: %s produtos processados', COUNT(*)),
    NOW()
FROM staging.produtos_entrada;

-- =============================================================================
-- PARTE 5: MERGE COM CONDIÇÕES COMPLEXAS (múltiplas ações WHEN)
-- =============================================================================

-- Scenario: sincronizar dimensão de clientes com SCD Tipo 1
-- (sobrescreve sempre — sem histórico)
MERGE INTO dw.dim_clientes AS destino
USING (
    -- Subquery na origem: transforma dados antes do merge
    SELECT
        cliente_id,
        nome,
        email,
        UPPER(uf)       AS uf,           -- padroniza UF para maiúsculas
        TRIM(cidade)    AS cidade,
        CASE
            WHEN pontos_fidelidade >= 10000 THEN 'diamante'
            WHEN pontos_fidelidade >=  5000 THEN 'platina'
            WHEN pontos_fidelidade >=  1000 THEN 'ouro'
            WHEN pontos_fidelidade >=   500 THEN 'prata'
            ELSE                               'bronze'
        END AS nivel_fidelidade
    FROM public.clientes
    WHERE ativo = TRUE
) AS origem
ON destino.sk_cliente_origem_id = origem.cliente_id   -- sk = surrogate key

WHEN MATCHED AND (
    destino.nome             IS DISTINCT FROM origem.nome
    OR destino.email         IS DISTINCT FROM origem.email
    OR destino.uf            IS DISTINCT FROM origem.uf
    OR destino.nivel_fidelidade IS DISTINCT FROM origem.nivel_fidelidade
) THEN
    UPDATE SET
        nome              = origem.nome,
        email             = origem.email,
        uf                = origem.uf,
        cidade            = origem.cidade,
        nivel_fidelidade  = origem.nivel_fidelidade,
        dt_atualizacao    = NOW()

WHEN NOT MATCHED THEN
    INSERT (sk_cliente_origem_id, nome, email, uf, cidade, nivel_fidelidade, dt_inicio, dt_fim, flag_atual)
    VALUES (origem.cliente_id, origem.nome, origem.email, origem.uf,
            origem.cidade, origem.nivel_fidelidade, NOW(), NULL, TRUE);

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ MERGE padrão SQL (PostgreSQL 15+, SQL Server, Oracle)
-- ✓ WHEN MATCHED / WHEN NOT MATCHED / DO NOTHING
-- ✓ MERGE com DELETE (NOT MATCHED BY SOURCE)
-- ✓ INSERT ON CONFLICT (UPSERT para PostgreSQL < 15 e MySQL)
-- ✓ Padrão ETL com carga incremental usando MERGE
-- ✓ MERGE com condições complexas e transformações na origem
-- ✓ IS DISTINCT FROM para comparação com NULLs
-- =============================================================================
-- Próximo módulo: 03-dql — SELECT e todas as cláusulas
-- =============================================================================
