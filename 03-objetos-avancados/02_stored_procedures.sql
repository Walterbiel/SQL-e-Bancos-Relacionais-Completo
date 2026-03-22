-- =============================================================================
-- MÓDULO 03 — OBJETOS AVANÇADOS
-- ARQUIVO: 02_stored_procedures.sql
-- TEMA: Stored Procedures e Functions em PL/pgSQL
-- =============================================================================
-- FUNCTION: retorna um valor; pode ser usada em SELECT
-- PROCEDURE: executa ações; chamada com CALL; pode ter COMMIT/ROLLBACK
-- PL/pgSQL: linguagem procedural do PostgreSQL (como PL/SQL do Oracle)
-- =============================================================================

-- =============================================================================
-- PARTE 1: FUNCTION SIMPLES (retorna escalar)
-- =============================================================================

-- Função que calcula a margem de lucro percentual
CREATE OR REPLACE FUNCTION util.calcular_margem(
    p_preco_venda  NUMERIC,    -- parâmetro de entrada
    p_preco_custo  NUMERIC     -- parâmetro de entrada
)
RETURNS NUMERIC                -- tipo de retorno
LANGUAGE plpgsql               -- linguagem
IMMUTABLE                      -- não modifica o banco; mesmos inputs = mesmo output (permite indexar)
AS $$
DECLARE
    v_margem NUMERIC;          -- variável local
BEGIN
    -- Protege contra divisão por zero
    IF p_preco_venda = 0 OR p_preco_venda IS NULL THEN
        RETURN NULL;
    END IF;

    v_margem := ROUND(
        (p_preco_venda - COALESCE(p_preco_custo, 0)) / p_preco_venda * 100,
        2
    );

    RETURN v_margem;
END;
$$;

COMMENT ON FUNCTION util.calcular_margem IS
    'Calcula margem bruta percentual: (venda - custo) / venda * 100';

-- Uso em SELECT:
SELECT
    nome,
    preco_custo,
    preco_venda,
    util.calcular_margem(preco_venda, preco_custo) AS margem_pct
FROM public.produtos
WHERE ativo = TRUE
ORDER BY margem_pct DESC;

-- =============================================================================
-- PARTE 2: FUNCTION COM LÓGICA COMPLEXA (IF, LOOP, EXCEPTION)
-- =============================================================================

-- Função que categoriza o cliente com base no histórico de compras
CREATE OR REPLACE FUNCTION util.classificar_cliente(
    p_cliente_id INT
)
RETURNS TEXT
LANGUAGE plpgsql
STABLE    -- não modifica banco; pode retornar resultados diferentes para mesma entrada
AS $$
DECLARE
    v_total_pedidos  INT;
    v_total_gasto    NUMERIC;
    v_ultimo_pedido  DATE;
    v_classificacao  TEXT;
BEGIN
    -- Busca métricas do cliente
    SELECT
        COUNT(pedido_id),
        COALESCE(SUM(valor_total), 0),
        MAX(data_pedido)::DATE
    INTO v_total_pedidos, v_total_gasto, v_ultimo_pedido
    FROM public.pedidos
    WHERE cliente_id = p_cliente_id;

    -- Lógica de classificação
    IF v_total_pedidos = 0 THEN
        v_classificacao := 'Sem compras';

    ELSIF v_ultimo_pedido < CURRENT_DATE - INTERVAL '6 months' THEN
        v_classificacao := 'Inativo (churn)';

    ELSIF v_total_gasto > 5000 AND v_total_pedidos > 10 THEN
        v_classificacao := 'VIP';

    ELSIF v_total_gasto > 1000 OR v_total_pedidos > 5 THEN
        v_classificacao := 'Fiel';

    ELSE
        v_classificacao := 'Ocasional';
    END IF;

    RETURN v_classificacao;

EXCEPTION
    WHEN OTHERS THEN
        -- Em caso de erro, retorna mensagem descritiva
        RETURN 'Erro: ' || SQLERRM;
END;
$$;

-- Uso:
SELECT
    cliente_id,
    nome,
    util.classificar_cliente(cliente_id) AS segmento
FROM public.clientes
WHERE ativo = TRUE
LIMIT 20;

-- =============================================================================
-- PARTE 3: FUNCTION QUE RETORNA UMA TABELA (RETURNS TABLE / SETOF)
-- =============================================================================

-- Função que retorna os top N produtos mais vendidos de uma categoria
CREATE OR REPLACE FUNCTION util.top_produtos_categoria(
    p_categoria_id INT,
    p_top_n        INT DEFAULT 10   -- parâmetro com valor padrão
)
RETURNS TABLE (                     -- define as colunas da tabela retornada
    produto_id     INT,
    nome           TEXT,
    unidades_vendidas BIGINT,
    receita_total  NUMERIC,
    ranking        BIGINT
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY            -- retorna o resultado de uma query
    SELECT
        p.produto_id,
        p.nome::TEXT,
        SUM(ip.quantidade)::BIGINT        AS unidades_vendidas,
        SUM(ip.subtotal)                  AS receita_total,
        RANK() OVER (ORDER BY SUM(ip.subtotal) DESC)::BIGINT AS ranking
    FROM       public.produtos      p
    INNER JOIN public.itens_pedido  ip ON ip.produto_id = p.produto_id
    WHERE      p.categoria_id = p_categoria_id
      AND      p.ativo = TRUE
    GROUP BY   p.produto_id, p.nome
    ORDER BY   receita_total DESC
    LIMIT      p_top_n;
END;
$$;

-- Uso em SELECT (chama como tabela):
SELECT * FROM util.top_produtos_categoria(1, 5);   -- top 5 de eletrônicos

-- =============================================================================
-- PARTE 4: STORED PROCEDURE (pode ter COMMIT/ROLLBACK)
-- =============================================================================
-- PROCEDURE é chamada com CALL (não usada em SELECT).
-- Pode controlar transações diretamente (diferente de functions).

-- Procedure de carga incremental de clientes para o DW
CREATE OR REPLACE PROCEDURE util.sp_carga_dim_clientes(
    p_data_inicio DATE DEFAULT CURRENT_DATE - 1   -- parâmetro opcional
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_inseridos   INT := 0;
    v_atualizados INT := 0;
    v_inicio      TIMESTAMP := NOW();
BEGIN
    RAISE NOTICE 'Iniciando carga de dim_clientes a partir de %', p_data_inicio;

    -- Passo 1: Desativa registros que mudaram (SCD Tipo 2)
    UPDATE dw.dim_clientes dc
    SET
        dt_fim    = CURRENT_DATE - 1,
        flag_atual = FALSE
    FROM public.clientes c
    WHERE dc.nk_cliente_id = c.cliente_id
      AND dc.flag_atual = TRUE
      AND c.atualizado_em::DATE >= p_data_inicio
      AND (
          dc.nome   IS DISTINCT FROM c.nome
          OR dc.email IS DISTINCT FROM c.email
          OR dc.uf    IS DISTINCT FROM c.uf
      );

    GET DIAGNOSTICS v_atualizados = ROW_COUNT;
    RAISE NOTICE 'Registros inativados no DW: %', v_atualizados;

    -- Passo 2: Insere registros novos ou atualizados
    INSERT INTO dw.dim_clientes (
        nk_cliente_id, nome, email, uf, cidade, nivel_fidelidade,
        faixa_etaria, dt_inicio, dt_fim, flag_atual
    )
    SELECT
        c.cliente_id,
        c.nome,
        c.email,
        c.uf,
        c.cidade,
        c.nivel_fidelidade,
        CASE
            WHEN DATE_PART('year', AGE(c.data_nascimento)) < 25 THEN '18-24'
            WHEN DATE_PART('year', AGE(c.data_nascimento)) < 35 THEN '25-34'
            WHEN DATE_PART('year', AGE(c.data_nascimento)) < 45 THEN '35-44'
            WHEN DATE_PART('year', AGE(c.data_nascimento)) < 55 THEN '45-54'
            ELSE '55+'
        END AS faixa_etaria,
        CURRENT_DATE   AS dt_inicio,
        NULL           AS dt_fim,
        TRUE           AS flag_atual
    FROM public.clientes c
    WHERE c.atualizado_em::DATE >= p_data_inicio
      AND c.ativo = TRUE
      -- Não duplica: evita inserir se já existe registro atual igual
      AND NOT EXISTS (
          SELECT 1 FROM dw.dim_clientes dc
          WHERE dc.nk_cliente_id = c.cliente_id
            AND dc.flag_atual = TRUE
            AND dc.nome = c.nome
            AND dc.email = c.email
      );

    GET DIAGNOSTICS v_inseridos = ROW_COUNT;
    RAISE NOTICE 'Registros inseridos no DW: %', v_inseridos;

    -- Passo 3: Log da carga
    RAISE NOTICE 'Carga concluída em % segundos. Inseridos: %, Atualizados: %',
        EXTRACT(EPOCH FROM (NOW() - v_inicio))::INT,
        v_inseridos,
        v_atualizados;

    COMMIT;   -- procedures podem fazer COMMIT diretamente

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE EXCEPTION 'Erro na carga de dim_clientes: %', SQLERRM;
END;
$$;

-- Chamada da procedure:
CALL util.sp_carga_dim_clientes('2024-01-01');  -- com data específica
CALL util.sp_carga_dim_clientes();              -- com data padrão (ontem)

-- =============================================================================
-- PARTE 5: FUNCTION COM CURSOR (processar linha a linha)
-- =============================================================================

-- Procedure que processa pedidos pendentes em fila (um por um)
CREATE OR REPLACE PROCEDURE util.sp_processar_fila_pedidos(
    p_limite INT DEFAULT 100
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_cursor   REFCURSOR;
    v_pedido   RECORD;
    v_contador INT := 0;
BEGIN
    -- Abre cursor para pedidos pendentes
    OPEN v_cursor FOR
        SELECT pedido_id, cliente_id, valor_total
        FROM   public.pedidos
        WHERE  status_id = (SELECT status_id FROM public.status_pedido WHERE codigo = 'AGUARDANDO_PAGAMENTO')
        ORDER  BY data_pedido ASC
        LIMIT  p_limite
        FOR UPDATE SKIP LOCKED;   -- lock otimista para processamento paralelo

    -- Itera pelo cursor
    LOOP
        FETCH v_cursor INTO v_pedido;
        EXIT WHEN NOT FOUND;   -- sai do loop quando não há mais linhas

        -- Lógica de processamento (simulado)
        UPDATE public.pedidos
        SET    status_id = (SELECT status_id FROM public.status_pedido WHERE codigo = 'PAGAMENTO_APROVADO')
        WHERE  pedido_id = v_pedido.pedido_id;

        v_contador := v_contador + 1;

        -- Commit a cada 10 registros (reduz tamanho da transação)
        IF v_contador % 10 = 0 THEN
            COMMIT;
            RAISE NOTICE 'Processados % pedidos...', v_contador;
        END IF;
    END LOOP;

    CLOSE v_cursor;
    COMMIT;   -- commit final

    RAISE NOTICE 'Total de pedidos processados: %', v_contador;
END;
$$;

-- =============================================================================
-- PARTE 6: GERENCIAMENTO DE FUNÇÕES E PROCEDURES
-- =============================================================================

-- Lista todas as funções e procedures do schema util
SELECT
    routine_name        AS nome,
    routine_type        AS tipo,      -- FUNCTION ou PROCEDURE
    data_type           AS retorno
FROM information_schema.routines
WHERE routine_schema = 'util'
ORDER BY routine_type, routine_name;

-- Mostra a definição de uma função
SELECT pg_get_functiondef('util.calcular_margem(numeric, numeric)'::regprocedure);

-- Remove função (informar assinatura completa com tipos dos parâmetros)
-- DROP FUNCTION IF EXISTS util.calcular_margem(NUMERIC, NUMERIC);
-- DROP PROCEDURE IF EXISTS util.sp_carga_dim_clientes(DATE);

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ FUNCTION escalar (retorna valor único)
-- ✓ FUNCTION com IF/ELSE e EXCEPTION handling
-- ✓ FUNCTION que retorna TABLE (RETURNS TABLE + RETURN QUERY)
-- ✓ STORED PROCEDURE (com CALL e controle de transação)
-- ✓ Parâmetros com valores padrão
-- ✓ CURSOR para processamento linha a linha
-- ✓ Commit parcial dentro de procedure (batches)
-- ✓ Gerenciamento: listar, inspecionar, remover
-- =============================================================================
-- Próximo arquivo: 03_functions.sql → 04_triggers.sql
-- =============================================================================
