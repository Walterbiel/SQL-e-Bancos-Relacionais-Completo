-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 03_delete.sql
-- TEMA: DML — DELETE e estratégias de remoção segura
-- =============================================================================

-- =============================================================================
-- PARTE 1: DELETE BÁSICO
-- =============================================================================

-- Sintaxe: DELETE FROM tabela WHERE condição;
-- SEMPRE use WHERE — sem ele, apaga TODAS as linhas!

-- Exclui um registro específico por ID
DELETE FROM public.historico_precos
WHERE historico_id = 999;

-- Exclui registros com condição de data
DELETE FROM public.log_pedidos
WHERE alterado_em < NOW() - INTERVAL '2 years';  -- logs com mais de 2 anos

-- =============================================================================
-- PARTE 2: DELETE COM SUBQUERY
-- =============================================================================

-- Exclui itens de pedidos cancelados (mantendo os itens de pedidos ativos)
DELETE FROM public.itens_pedido
WHERE pedido_id IN (
    SELECT pedido_id
    FROM   public.pedidos p
    JOIN   public.status_pedido sp ON sp.status_id = p.status_id
    WHERE  sp.codigo = 'CANCELADO'
      AND  p.data_pedido < NOW() - INTERVAL '6 months'
);

-- =============================================================================
-- PARTE 3: DELETE COM USING (JOIN implícito — PostgreSQL)
-- =============================================================================

-- Exclui clientes inativos que nunca fizeram pedidos
DELETE FROM public.clientes c
USING (
    SELECT cliente_id FROM public.clientes
    EXCEPT
    SELECT DISTINCT cliente_id FROM public.pedidos
) sem_pedidos
WHERE c.cliente_id = sem_pedidos.cliente_id
  AND c.ativo = FALSE
  AND c.criado_em < NOW() - INTERVAL '1 year';

-- =============================================================================
-- PARTE 4: DELETE COM RETURNING
-- =============================================================================

-- Exclui e retorna os registros deletados (para logging)
DELETE FROM public.historico_precos
WHERE alterado_em < NOW() - INTERVAL '90 days'
RETURNING
    historico_id,
    produto_id,
    preco_anterior,
    preco_novo,
    alterado_em;

-- =============================================================================
-- PARTE 5: DELETE COM CTE (arquiva antes de deletar)
-- =============================================================================

-- Padrão "archive and delete": move para tabela de arquivo antes de excluir
WITH registros_para_arquivar AS (
    DELETE FROM public.log_pedidos
    WHERE alterado_em < NOW() - INTERVAL '1 year'
    RETURNING *              -- retorna todas as colunas dos registros deletados
)
INSERT INTO public.log_pedidos  -- aqui seria uma tabela de arquivo separada
    SELECT * FROM registros_para_arquivar;
-- Na prática: substitua o INSERT por uma tabela de arquivo real

-- =============================================================================
-- PARTE 6: SOFT DELETE — A ALTERNATIVA PREFERIDA EM ENGENHARIA DE DADOS
-- =============================================================================

-- Nunca delete fisicamente registros de negócio — use soft delete
UPDATE public.clientes
SET
    ativo         = FALSE,
    atualizado_em = NOW()
WHERE cliente_id = 100;

-- Para conformidade com LGPD: anonimize dados pessoais sem deletar o registro
UPDATE public.clientes
SET
    nome                = 'ANONIMIZADO',
    email               = 'anonimizado_' || cliente_id || '@removido.com',
    cpf                 = NULL,
    telefone            = NULL,
    email_anonimizado   = TRUE,
    data_anonimizacao   = NOW(),
    atualizado_em       = NOW()
WHERE cliente_id = 100;

-- =============================================================================
-- PARTE 7: TRUNCATE vs DELETE — QUANDO USAR CADA UM
-- =============================================================================
/*
╔══════════════════╦═══════════════════════════╦════════════════════════════╗
║ CARACTERÍSTICA   ║ DELETE                    ║ TRUNCATE                   ║
╠══════════════════╬═══════════════════════════╬════════════════════════════╣
║ Velocidade       ║ Lento (linha a linha)     ║ Muito rápido               ║
║ WHERE            ║ Sim (filtra linhas)       ║ Não (apaga tudo)           ║
║ ROLLBACK         ║ Sim                       ║ Sim (PostgreSQL) / Não(MySQL)║
║ Triggers         ║ Dispara triggers          ║ NÃO dispara triggers       ║
║ Sequences        ║ Não reseta                ║ Reseta com RESTART IDENTITY║
║ WAL (logs)       ║ Gera WAL por linha        ║ Gera WAL mínimo            ║
║ Uso típico       ║ Remoção seletiva          ║ Esvaziar tabela staging    ║
╚══════════════════╩═══════════════════════════╩════════════════════════════╝
*/

-- TRUNCATE: ideal para esvaziar tabelas de staging antes de recarregar
TRUNCATE TABLE public.resumo_clientes_regiao RESTART IDENTITY;

-- DELETE: quando precisa de WHERE ou de disparar triggers
DELETE FROM public.clientes_historico
WHERE criado_em < NOW() - INTERVAL '5 years';

-- =============================================================================
-- PARTE 8: CHECKLIST DE SEGURANÇA ANTES DO DELETE EM PRODUÇÃO
-- =============================================================================

-- Passo 1: Conte quantas linhas serão afetadas
SELECT COUNT(*) AS linhas_a_deletar
FROM   public.log_pedidos
WHERE  alterado_em < NOW() - INTERVAL '2 years';

-- Passo 2: Veja uma amostra das linhas
SELECT *
FROM   public.log_pedidos
WHERE  alterado_em < NOW() - INTERVAL '2 years'
LIMIT  10;

-- Passo 3: Execute dentro de uma transação (segurança)
BEGIN;
    DELETE FROM public.log_pedidos
    WHERE alterado_em < NOW() - INTERVAL '2 years';

    -- Verifique o resultado antes de confirmar
    SELECT COUNT(*) FROM public.log_pedidos;

    -- Se estiver correto:
COMMIT;
    -- Se não estiver:
-- ROLLBACK;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ DELETE básico com WHERE (obrigatório)
-- ✓ DELETE com subquery
-- ✓ DELETE com USING (JOIN implícito)
-- ✓ DELETE com RETURNING (auditoria)
-- ✓ DELETE com CTE (archive-and-delete)
-- ✓ Soft delete e anonimização (LGPD)
-- ✓ TRUNCATE vs DELETE — comparação completa
-- ✓ Checklist de segurança em produção
-- =============================================================================
-- Próximo arquivo: 04_merge.sql
-- =============================================================================
