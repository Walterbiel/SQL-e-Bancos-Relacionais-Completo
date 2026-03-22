-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 01_transactions.sql
-- TEMA: TCL — Transaction Control Language (Controle de Transações)
-- =============================================================================
-- TCL controla a execução de TRANSAÇÕES no banco de dados.
-- Comandos: BEGIN, COMMIT, ROLLBACK, SAVEPOINT, RELEASE SAVEPOINT
--
-- TRANSAÇÃO = conjunto de operações que formam uma unidade lógica.
-- Ou todas as operações ocorrem, ou nenhuma ocorre (atomicidade).
--
-- PROPRIEDADES ACID:
--   A — Atomicidade: tudo ou nada
--   C — Consistência: banco passa de um estado válido para outro estado válido
--   I — Isolamento: transações concorrentes não interferem entre si
--   D — Durabilidade: dados confirmados (COMMIT) persistem mesmo após falha
-- =============================================================================

-- =============================================================================
-- PARTE 1: TRANSAÇÃO BÁSICA
-- =============================================================================

-- Exemplo clássico: transferência bancária
-- Sem transação, se a segunda operação falhar, o saldo ficaria inconsistente.

BEGIN;   -- inicia a transação (ou: START TRANSACTION)

    -- Debita R$500 da conta origem
    UPDATE public.clientes
    SET    pontos_fidelidade = pontos_fidelidade - 500
    WHERE  cliente_id = 1;

    -- Credita R$500 na conta destino
    UPDATE public.clientes
    SET    pontos_fidelidade = pontos_fidelidade + 500
    WHERE  cliente_id = 2;

    -- Verifica se ficou consistente (os pontos totais devem ser os mesmos)
    -- Em uma aplicação real, este SELECT poderia estar na lógica da aplicação
    SELECT SUM(pontos_fidelidade) FROM public.clientes;

COMMIT;  -- confirma TODAS as operações da transação

-- Se houvesse um erro entre o primeiro e segundo UPDATE:
-- ROLLBACK;  -- desfaz TODAS as operações desde o BEGIN

-- =============================================================================
-- PARTE 2: ROLLBACK — DESFAZENDO A TRANSAÇÃO
-- =============================================================================

BEGIN;

    -- Simula um erro durante a carga de dados
    INSERT INTO public.produtos (nome, categoria_id, preco_venda)
    VALUES ('Produto Teste', 1, 99.90);

    -- Simulação de erro: consulta revela que o produto já existe
    -- (na prática, a aplicação detecta o erro e decide fazer ROLLBACK)
    DO $$
    BEGIN
        -- Simula verificação de negócio
        IF EXISTS (SELECT 1 FROM public.produtos WHERE nome = 'Produto Teste') THEN
            RAISE EXCEPTION 'Produto já existe!';
        END IF;
    END;
    $$;

ROLLBACK;  -- desfaz o INSERT — o produto não fica no banco

-- =============================================================================
-- PARTE 3: SAVEPOINT — PONTOS DE RESTAURAÇÃO PARCIAIS
-- =============================================================================
-- Permite desfazer PARTE de uma transação, sem cancelar tudo.

BEGIN;

    -- Operação 1: inserir cliente (crítico — não pode ser desfeito)
    INSERT INTO public.clientes (nome, email, uf, cidade)
    VALUES ('Cliente Teste SAVEPOINT', 'sp_teste@email.com', 'SP', 'São Paulo');

    SAVEPOINT apos_cliente;   -- marca ponto de restauração

    -- Operação 2: inserir pedido (pode falhar)
    INSERT INTO public.pedidos (cliente_id, status_id, valor_subtotal)
    VALUES (currval('public.clientes_cliente_id_seq'), 1, 0);

    SAVEPOINT apos_pedido;    -- outro ponto de restauração

    -- Operação 3: inserir item com erro (produto inválido)
    -- Esta vai gerar erro pois produto_id 9999 não existe
    -- INSERT INTO public.itens_pedido (pedido_id, produto_id, quantidade, preco_unitario)
    -- VALUES (currval('public.pedidos_pedido_id_seq'), 9999, 1, 100.00);

    -- Ao detectar o erro, volta ao savepoint (cliente e pedido são mantidos)
    ROLLBACK TO SAVEPOINT apos_pedido;

    -- Remove o savepoint (libera memória)
    RELEASE SAVEPOINT apos_pedido;

COMMIT;   -- confirma apenas cliente + pedido (item foi revertido)

-- =============================================================================
-- PARTE 4: ISOLAMENTO DE TRANSAÇÕES
-- =============================================================================
-- O nível de isolamento define o que uma transação enxerga das outras.
/*
NÍVEL               DIRTY READ   NON-REPEATABLE   PHANTOM READ
─────────────────────────────────────────────────────────────────
READ UNCOMMITTED    Possível     Possível          Possível
READ COMMITTED      Impossível   Possível          Possível  ← padrão PostgreSQL
REPEATABLE READ     Impossível   Impossível        Possível
SERIALIZABLE        Impossível   Impossível        Impossível

DIRTY READ:          lê dados de outra transação ainda não confirmada
NON-REPEATABLE READ: mesma query retorna resultados diferentes dentro da transação
PHANTOM READ:        novas linhas aparecem entre duas leituras da mesma query
*/

-- Define o nível de isolamento para a transação atual
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
    -- Nível mais rigoroso: garante que o resultado é equivalente
    -- a executar as transações uma após a outra (sequencialmente)
    SELECT COUNT(*) FROM public.pedidos;
    -- Qualquer outra transação que inserir pedidos não afetará esta leitura
COMMIT;

-- Nível padrão (READ COMMITTED) — mais comum e melhor performance
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
    -- Cada query dentro desta transação vê apenas dados já comitados
    SELECT * FROM public.clientes WHERE ativo = TRUE;
COMMIT;

-- =============================================================================
-- PARTE 5: TRANSAÇÕES EM PIPELINES ETL
-- =============================================================================
-- Em pipelines de dados, transações garantem que a carga seja atômica:
-- ou todos os dados chegam, ou nenhum chega.

BEGIN;
    -- Passo 1: limpa a tabela de staging antes de recarregar
    TRUNCATE TABLE staging.produtos_entrada RESTART IDENTITY;

    -- Passo 2: carrega novos dados (simulado)
    INSERT INTO staging.produtos_entrada (sku, nome, preco_venda, estoque_atual)
    VALUES
        ('SKU-100', 'Produto ETL A', 100.00, 50),
        ('SKU-101', 'Produto ETL B', 200.00, 30),
        ('SKU-102', 'Produto ETL C', 300.00, 10);

    -- Passo 3: valida os dados antes de confirmar
    DO $$
    DECLARE v_invalidos INT;
    BEGIN
        -- Verifica se há registros com preço zero ou negativo
        SELECT COUNT(*) INTO v_invalidos
        FROM staging.produtos_entrada
        WHERE preco_venda <= 0;

        IF v_invalidos > 0 THEN
            RAISE EXCEPTION 'Encontrados % produtos com preço inválido!', v_invalidos;
        END IF;

        RAISE NOTICE 'Validação OK. Confirmando carga...';
    END;
    $$;

    -- Passo 4: só chegamos aqui se a validação passou
    INSERT INTO public.log_pedidos (pedido_id, status_anterior, status_novo, observacao)
    VALUES (0, NULL, 0, 'Carga ETL concluída com sucesso');

COMMIT;
-- Se qualquer passo falhar: ROLLBACK automático e nada fica no banco.

-- =============================================================================
-- PARTE 6: DEADLOCK — SITUAÇÃO DE IMPASSE
-- =============================================================================
/*
DEADLOCK ocorre quando:
  → Transação A está esperando Transação B liberar um lock
  → Transação B está esperando Transação A liberar um lock
  → Nenhuma pode avançar — impasse!

PostgreSQL detecta deadlock automaticamente e cancela uma das transações.

COMO EVITAR:
  1. Sempre acesse tabelas na MESMA ORDEM em todas as transações
  2. Use transações curtas (BEGIN ... COMMIT rápido)
  3. Use SELECT ... FOR UPDATE para sinalizar intenção de update
  4. Evite interação humana dentro de uma transação aberta
*/

-- SELECT ... FOR UPDATE: "trava" as linhas para update (evita dirty read)
BEGIN;
    SELECT * FROM public.produtos
    WHERE produto_id = 1
    FOR UPDATE;           -- bloqueia a linha para outras transações

    -- Agora só esta transação pode modificar produto_id = 1
    UPDATE public.produtos
    SET    estoque_atual = estoque_atual - 1
    WHERE  produto_id = 1;

COMMIT;

-- SELECT ... FOR UPDATE SKIP LOCKED: pula linhas que estão travadas
-- Útil em filas de processamento (cada worker pega linhas diferentes)
BEGIN;
    SELECT pedido_id, status_id
    FROM   public.pedidos
    WHERE  status_id = 1    -- aguardando pagamento
    LIMIT  10
    FOR UPDATE SKIP LOCKED; -- ignora linhas que outros workers já pegaram
COMMIT;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ BEGIN / COMMIT / ROLLBACK (transação básica)
-- ✓ ACID: Atomicidade, Consistência, Isolamento, Durabilidade
-- ✓ SAVEPOINT e ROLLBACK TO SAVEPOINT
-- ✓ Níveis de isolamento: READ COMMITTED, REPEATABLE READ, SERIALIZABLE
-- ✓ Transações em pipelines ETL (carga atômica)
-- ✓ Deadlock: o que é e como evitar
-- ✓ SELECT FOR UPDATE e SKIP LOCKED (locking explícito)
-- =============================================================================
-- Próximo módulo: 02-modelagem — Modelagem relacional e dimensional
-- =============================================================================
