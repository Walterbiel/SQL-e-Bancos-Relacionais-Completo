-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 02_update.sql
-- TEMA: DML — UPDATE
-- OBJETIVO: Modificar registros existentes de forma segura e eficiente.
-- =============================================================================
-- REGRA DE OURO DO UPDATE:
--   SEMPRE execute um SELECT com o mesmo WHERE antes de rodar o UPDATE.
--   Confirme quantas linhas serão afetadas antes de modificar.
--   Em produção, execute dentro de uma transação e faça ROLLBACK se necessário.
-- =============================================================================

-- =============================================================================
-- PARTE 1: UPDATE BÁSICO
-- =============================================================================

-- Sintaxe:
-- UPDATE tabela SET coluna1 = valor1, coluna2 = valor2 WHERE condição;

-- NUNCA faça UPDATE sem WHERE (a não ser que queira atualizar TODAS as linhas)

-- Atualiza o telefone de um cliente específico
UPDATE public.clientes
SET
    telefone      = '11988887777',
    atualizado_em = NOW()             -- boa prática: sempre atualizar timestamp
WHERE cliente_id = 1;

-- Atualiza múltiplas colunas de uma vez
UPDATE public.produtos
SET
    preco_venda   = preco_venda * 1.10,   -- reajuste de 10%
    atualizado_em = NOW()
WHERE categoria_id = 1                    -- apenas eletrônicos
  AND ativo = TRUE;                       -- apenas ativos

-- =============================================================================
-- PARTE 2: UPDATE COM EXPRESSÕES E FUNÇÕES
-- =============================================================================

-- Incrementa o estoque (expressão usando o valor atual da própria coluna)
UPDATE public.produtos
SET
    estoque_atual = estoque_atual + 50,  -- soma ao valor atual
    atualizado_em = NOW()
WHERE produto_id = 1;

-- Padroniza texto: converte email para minúsculas
UPDATE public.clientes
SET email = LOWER(TRIM(email))   -- TRIM remove espaços, LOWER converte
WHERE email <> LOWER(TRIM(email));  -- só atualiza os que precisam (otimização)

-- Atualiza campo de texto com concatenação
UPDATE public.produtos
SET nome = TRIM(nome) || ' [PROMOÇÃO]'
WHERE preco_venda < 50.00
  AND ativo = TRUE;

-- =============================================================================
-- PARTE 3: UPDATE COM SUBQUERY
-- =============================================================================

-- Atualiza o valor total do pedido calculando a partir dos itens
UPDATE public.pedidos p
SET valor_subtotal = (
    SELECT COALESCE(SUM(ip.subtotal), 0)   -- COALESCE retorna 0 se não houver itens
    FROM   public.itens_pedido ip
    WHERE  ip.pedido_id = p.pedido_id
)
WHERE p.pedido_id = 1;

-- Atualiza o nível de fidelidade baseado em pontos acumulados
UPDATE public.clientes
SET nivel_fidelidade =
    CASE
        WHEN pontos_fidelidade >= 10000 THEN 'diamante'
        WHEN pontos_fidelidade >=  5000 THEN 'platina'
        WHEN pontos_fidelidade >=  1000 THEN 'ouro'
        WHEN pontos_fidelidade >=   500 THEN 'prata'
        ELSE 'bronze'
    END
WHERE ativo = TRUE;

-- =============================================================================
-- PARTE 4: UPDATE COM FROM (JOIN implícito — PostgreSQL)
-- =============================================================================
-- Muito mais eficiente que subquery correlacionada para grandes volumes.
-- Permite usar dados de outra tabela na atualização.

-- Sintaxe PostgreSQL (UPDATE ... FROM):
-- UPDATE tabela_alvo
-- SET coluna = outra_tabela.valor
-- FROM outra_tabela
-- WHERE condição_de_join

-- Atualiza o campo 'uf' dos pedidos baseado no uf do cliente
-- (evita subquery correlacionada — mais rápido com FROM)
ALTER TABLE public.pedidos ADD COLUMN IF NOT EXISTS uf_cliente CHAR(2);

UPDATE public.pedidos p
SET uf_cliente = c.uf
FROM public.clientes c
WHERE p.cliente_id = c.cliente_id
  AND p.uf_cliente IS NULL;   -- só atualiza os que ainda não têm

-- UPDATE com JOIN em múltiplas tabelas (encadeado via FROM)
-- Atualiza nome da categoria nos produtos baseado na tabela de categorias
ALTER TABLE public.produtos ADD COLUMN IF NOT EXISTS categoria_nome VARCHAR(100);

UPDATE public.produtos p
SET categoria_nome = cat.nome
FROM public.categorias cat
WHERE p.categoria_id = cat.categoria_id;

-- =============================================================================
-- PARTE 5: UPDATE COM CTE (WITH ... UPDATE)
-- =============================================================================

-- Identifica os top 10 clientes por valor gasto e aumenta seus pontos
WITH top_clientes AS (
    SELECT
        p.cliente_id,
        SUM(p.valor_total)     AS total_gasto,
        COUNT(p.pedido_id)     AS qtd_pedidos
    FROM   public.pedidos p
    WHERE  p.data_pedido >= NOW() - INTERVAL '90 days'   -- últimos 90 dias
    GROUP BY p.cliente_id
    ORDER BY total_gasto DESC
    LIMIT 10
)
UPDATE public.clientes c
SET
    pontos_fidelidade = pontos_fidelidade + FLOOR(tc.total_gasto / 10),  -- 1 ponto a cada R$10
    atualizado_em     = NOW()
FROM top_clientes tc
WHERE c.cliente_id = tc.cliente_id;

-- =============================================================================
-- PARTE 6: UPDATE COM RETURNING
-- =============================================================================

-- Atualiza e retorna os registros afetados (útil para logging ou auditoria)
UPDATE public.pedidos
SET status_id = (
    SELECT status_id FROM public.status_pedido WHERE codigo = 'ENVIADO'
)
WHERE data_pedido < NOW() - INTERVAL '3 days'
  AND status_id = (
    SELECT status_id FROM public.status_pedido WHERE codigo = 'PAGAMENTO_APROVADO'
  )
RETURNING
    pedido_id,
    cliente_id,
    data_pedido,
    NOW() AS atualizado_em;

-- =============================================================================
-- PARTE 7: BULK UPDATE EM LOTES (para tabelas grandes)
-- =============================================================================
-- Atualizar milhões de linhas de uma vez pode:
--   → Causar lock na tabela inteira
--   → Gerar grande quantidade de WAL (Write-Ahead Log)
--   → Impactar performance de outros usuários
-- Solução: atualizar em lotes usando LIMIT (ou por ID range)

-- Padrão de update em lotes (PL/pgSQL ou via aplicação):
DO $$
DECLARE
    v_batch_size   INT := 1000;      -- tamanho do lote
    v_offset       INT := 0;          -- controle de posição
    v_updated      INT;               -- linhas atualizadas no lote
BEGIN
    LOOP
        -- Atualiza um lote de 1000 registros por vez
        UPDATE public.clientes
        SET    atualizado_em = NOW()
        WHERE  cliente_id IN (
            SELECT cliente_id
            FROM   public.clientes
            WHERE  atualizado_em < NOW() - INTERVAL '1 year'
              AND  ativo = TRUE
            ORDER BY cliente_id
            LIMIT  v_batch_size
            OFFSET v_offset
        );

        GET DIAGNOSTICS v_updated = ROW_COUNT;  -- quantas linhas foram atualizadas

        -- Se não atualizou nenhuma linha, termina o loop
        EXIT WHEN v_updated = 0;

        v_offset := v_offset + v_batch_size;

        RAISE NOTICE 'Lote atualizado: % registros (offset: %)', v_updated, v_offset;
    END LOOP;
END;
$$;

-- =============================================================================
-- PARTE 8: SOFT UPDATE — ATUALIZAÇÃO SEGURA COM HISTÓRICO
-- =============================================================================
-- Em pipelines de dados, prefira registrar mudanças em vez de sobrescrever.
-- Padrão: inserir nova linha ao invés de UPDATE (SCD Tipo 2 — ver módulo 07).

-- Exemplo simples: antes de atualizar preço, registra o histórico
CREATE TABLE IF NOT EXISTS public.historico_precos (
    historico_id   SERIAL    PRIMARY KEY,
    produto_id     INT       NOT NULL,
    preco_anterior NUMERIC(12,2),
    preco_novo     NUMERIC(12,2),
    alterado_em    TIMESTAMP DEFAULT NOW(),
    motivo         TEXT
);

-- Registra o histórico e depois atualiza
WITH preco_atual AS (
    SELECT produto_id, preco_venda
    FROM   public.produtos
    WHERE  produto_id = 1
)
INSERT INTO public.historico_precos (produto_id, preco_anterior, preco_novo, motivo)
SELECT produto_id, preco_venda, preco_venda * 1.15, 'Reajuste anual 2024'
FROM   preco_atual;

UPDATE public.produtos
SET    preco_venda   = preco_venda * 1.15,
       atualizado_em = NOW()
WHERE  produto_id = 1;

-- =============================================================================
-- VERIFICAÇÃO E AUDITORIA
-- =============================================================================

-- Antes de executar um UPDATE massivo, SEMPRE rode o SELECT equivalente:
SELECT
    COUNT(*)                    AS linhas_afetadas,
    MIN(produto_id)             AS menor_id,
    MAX(produto_id)             AS maior_id,
    AVG(preco_venda)            AS preco_medio_atual,
    AVG(preco_venda * 1.10)     AS preco_medio_apos_reajuste
FROM public.produtos
WHERE categoria_id = 1
  AND ativo = TRUE;
-- → Revise este resultado ANTES de executar o UPDATE.

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ UPDATE básico com WHERE (obrigatório)
-- ✓ UPDATE com expressões e funções SQL
-- ✓ UPDATE com subquery correlacionada
-- ✓ CASE WHEN dentro de UPDATE
-- ✓ UPDATE com FROM (JOIN implícito — mais eficiente)
-- ✓ UPDATE com CTE (legibilidade em updates complexos)
-- ✓ RETURNING para capturar registros afetados
-- ✓ Bulk update em lotes (para não travar tabelas grandes)
-- ✓ Padrão de histórico antes de atualizar (auditoria e rastreabilidade)
-- =============================================================================
-- Próximo arquivo: 03_delete.sql
-- =============================================================================
