-- =============================================================================
-- MÓDULO 03 — OBJETOS AVANÇADOS
-- ARQUIVO: 04_triggers.sql
-- TEMA: Triggers — gatilhos automáticos
-- =============================================================================
-- TRIGGER = código que executa AUTOMATICAMENTE quando um evento ocorre.
-- Eventos: INSERT, UPDATE, DELETE, TRUNCATE
-- Momentos: BEFORE, AFTER, INSTEAD OF (para views)
-- Escopo: FOR EACH ROW (por linha) ou FOR EACH STATEMENT (por instrução)
-- =============================================================================

-- =============================================================================
-- PARTE 1: TRIGGER DE ATUALIZAÇÃO DE TIMESTAMP
-- =============================================================================
-- O padrão mais comum: atualiza 'atualizado_em' automaticamente no UPDATE.

-- Função trigger (retorna TRIGGER, não um tipo comum)
CREATE OR REPLACE FUNCTION util.fn_atualizar_timestamp()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- NEW = registro novo (após a modificação)
    -- OLD = registro anterior (antes da modificação)
    NEW.atualizado_em := NOW();   -- sobrescreve o campo com o timestamp atual
    RETURN NEW;                    -- deve retornar NEW para BEFORE triggers
END;
$$;

COMMENT ON FUNCTION util.fn_atualizar_timestamp IS
    'Trigger genérica para atualizar o campo atualizado_em automaticamente.';

-- Aplica o trigger na tabela de clientes
CREATE OR REPLACE TRIGGER trg_clientes_atualizado_em
    BEFORE UPDATE                   -- executa ANTES do UPDATE
    ON public.clientes
    FOR EACH ROW                    -- executa para cada linha modificada
    EXECUTE FUNCTION util.fn_atualizar_timestamp();

-- Aplica o mesmo trigger em produtos e funcionários
CREATE OR REPLACE TRIGGER trg_produtos_atualizado_em
    BEFORE UPDATE ON public.produtos
    FOR EACH ROW EXECUTE FUNCTION util.fn_atualizar_timestamp();

CREATE OR REPLACE TRIGGER trg_funcionarios_atualizado_em
    BEFORE UPDATE ON public.funcionarios
    FOR EACH ROW EXECUTE FUNCTION util.fn_atualizar_timestamp();

-- =============================================================================
-- PARTE 2: TRIGGER DE AUDITORIA (LOG DE ALTERAÇÕES)
-- =============================================================================

-- Tabela de auditoria genérica
CREATE TABLE IF NOT EXISTS public.auditoria (
    auditoria_id  BIGSERIAL   PRIMARY KEY,
    tabela        TEXT        NOT NULL,
    operacao      TEXT        NOT NULL,   -- INSERT, UPDATE, DELETE
    usuario       TEXT        NOT NULL,   -- quem fez a alteração
    executado_em  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    dados_antigos JSONB,                  -- registro ANTES da alteração
    dados_novos   JSONB,                  -- registro DEPOIS da alteração
    ip_origem     INET                    -- IP do usuário (se passado pela app)
);

COMMENT ON TABLE public.auditoria IS
    'Log de auditoria de alterações em tabelas sensíveis.';

CREATE INDEX IF NOT EXISTS idx_auditoria_tabela ON public.auditoria(tabela);
CREATE INDEX IF NOT EXISTS idx_auditoria_data   ON public.auditoria(executado_em);

-- Função trigger de auditoria
CREATE OR REPLACE FUNCTION util.fn_auditar_tabela()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER   -- executa com permissões do dono da função (não do usuário)
AS $$
BEGIN
    INSERT INTO public.auditoria (
        tabela,
        operacao,
        usuario,
        dados_antigos,
        dados_novos,
        ip_origem
    )
    VALUES (
        TG_TABLE_NAME,                        -- nome da tabela que disparou o trigger
        TG_OP,                                -- INSERT, UPDATE, DELETE
        SESSION_USER,                          -- usuário da sessão atual
        CASE TG_OP WHEN 'INSERT' THEN NULL    -- sem dado antigo em INSERT
                   ELSE row_to_json(OLD)::JSONB  -- converte linha OLD para JSON
        END,
        CASE TG_OP WHEN 'DELETE' THEN NULL    -- sem dado novo em DELETE
                   ELSE row_to_json(NEW)::JSONB  -- converte linha NEW para JSON
        END,
        -- Tenta pegar IP da aplicação (se configurado via SET LOCAL)
        NULLIF(current_setting('app.ip_usuario', TRUE), '')::INET
    );

    -- BEFORE triggers devem retornar NEW (ou OLD para DELETE)
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    ELSE
        RETURN NEW;
    END IF;
END;
$$;

-- Aplica auditoria na tabela de clientes
CREATE OR REPLACE TRIGGER trg_auditoria_clientes
    AFTER INSERT OR UPDATE OR DELETE    -- após qualquer modificação
    ON public.clientes
    FOR EACH ROW
    EXECUTE FUNCTION util.fn_auditar_tabela();

-- =============================================================================
-- PARTE 3: TRIGGER DE VALIDAÇÃO DE NEGÓCIO (BEFORE)
-- =============================================================================

-- Trigger que impede rebaixamento de status de pedido (regra de negócio)
CREATE OR REPLACE FUNCTION util.fn_validar_status_pedido()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ordem_antiga  SMALLINT;
    v_ordem_nova    SMALLINT;
BEGIN
    -- Busca a ordem dos status
    SELECT ordem INTO v_ordem_antiga
    FROM public.status_pedido WHERE status_id = OLD.status_id;

    SELECT ordem INTO v_ordem_nova
    FROM public.status_pedido WHERE status_id = NEW.status_id;

    -- Permite: avançar status, cancelar (status 6) ou devolver (status 7)
    IF v_ordem_nova < v_ordem_antiga
       AND NEW.status_id NOT IN (6, 7)  -- cancelado e devolvido são permitidos
    THEN
        RAISE EXCEPTION
            'Transição de status inválida: não é possível retroceder de "%" para "%".',
            (SELECT codigo FROM public.status_pedido WHERE status_id = OLD.status_id),
            (SELECT codigo FROM public.status_pedido WHERE status_id = NEW.status_id);
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_validar_status_pedido
    BEFORE UPDATE OF status_id   -- só dispara quando status_id muda
    ON public.pedidos
    FOR EACH ROW
    EXECUTE FUNCTION util.fn_validar_status_pedido();

-- =============================================================================
-- PARTE 4: TRIGGER DE ATUALIZAÇÃO DE ESTOQUE
-- =============================================================================

-- Trigger que atualiza estoque ao confirmar pedido
CREATE OR REPLACE FUNCTION util.fn_atualizar_estoque()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_status_novo  VARCHAR(30);
    v_status_velho VARCHAR(30);
BEGIN
    SELECT codigo INTO v_status_novo  FROM public.status_pedido WHERE status_id = NEW.status_id;
    SELECT codigo INTO v_status_velho FROM public.status_pedido WHERE status_id = OLD.status_id;

    -- Quando pedido é confirmado (pagamento aprovado): debita estoque
    IF v_status_novo = 'PAGAMENTO_APROVADO' AND v_status_velho = 'AGUARDANDO_PAGAMENTO' THEN
        UPDATE public.produtos p
        SET    estoque_atual = p.estoque_atual - ip.quantidade
        FROM   public.itens_pedido ip
        WHERE  ip.produto_id = p.produto_id
          AND  ip.pedido_id  = NEW.pedido_id;

        -- Verifica se algum produto ficou com estoque negativo
        IF EXISTS (
            SELECT 1
            FROM   public.produtos p
            JOIN   public.itens_pedido ip ON ip.produto_id = p.produto_id
            WHERE  ip.pedido_id = NEW.pedido_id
              AND  p.estoque_atual < 0
        ) THEN
            RAISE EXCEPTION 'Estoque insuficiente para um ou mais produtos do pedido %', NEW.pedido_id;
        END IF;

    -- Quando pedido é devolvido: credita estoque de volta
    ELSIF v_status_novo = 'DEVOLVIDO' THEN
        UPDATE public.produtos p
        SET    estoque_atual = p.estoque_atual + ip.quantidade
        FROM   public.itens_pedido ip
        WHERE  ip.produto_id = p.produto_id
          AND  ip.pedido_id  = NEW.pedido_id;
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_atualizar_estoque
    AFTER UPDATE OF status_id
    ON public.pedidos
    FOR EACH ROW
    EXECUTE FUNCTION util.fn_atualizar_estoque();

-- =============================================================================
-- PARTE 5: TRIGGER INSTEAD OF (em VIEWS)
-- =============================================================================
-- Permite fazer INSERT/UPDATE/DELETE em uma view não-atualizável.

-- View complexa que normalmente não seria atualizável
CREATE OR REPLACE VIEW public.vw_clientes_completo AS
SELECT
    c.cliente_id, c.nome, c.email, c.cpf, c.telefone,
    c.uf, c.cidade, c.ativo,
    r.nome AS regiao_nome
FROM public.clientes c
LEFT JOIN public.regioes r ON r.regiao_id = c.regiao_id;

-- Trigger INSTEAD OF que redireciona o INSERT para a tabela base
CREATE OR REPLACE FUNCTION util.fn_inserir_via_view_clientes()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO public.clientes (nome, email, cpf, telefone, uf, cidade, ativo)
    VALUES (NEW.nome, NEW.email, NEW.cpf, NEW.telefone, NEW.uf, NEW.cidade,
            COALESCE(NEW.ativo, TRUE));
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_inserir_cliente_via_view
    INSTEAD OF INSERT         -- intercepta o INSERT na view
    ON public.vw_clientes_completo
    FOR EACH ROW
    EXECUTE FUNCTION util.fn_inserir_via_view_clientes();

-- Agora este INSERT funciona mesmo sendo uma view complexa:
-- INSERT INTO public.vw_clientes_completo (nome, email, uf) VALUES ('Teste', 't@t.com', 'SP');

-- =============================================================================
-- PARTE 6: GERENCIAMENTO DE TRIGGERS
-- =============================================================================

-- Lista todos os triggers do banco
SELECT
    trigger_name        AS trigger,
    event_manipulation  AS evento,
    event_object_table  AS tabela,
    action_timing       AS momento,
    action_orientation  AS escopo
FROM information_schema.triggers
WHERE trigger_schema = 'public'
ORDER BY event_object_table, trigger_name;

-- Desabilita um trigger temporariamente (ex: durante carga massiva)
ALTER TABLE public.clientes DISABLE TRIGGER trg_auditoria_clientes;
-- ... carga massiva sem overhead de auditoria ...
ALTER TABLE public.clientes ENABLE  TRIGGER trg_auditoria_clientes;

-- Desabilita TODOS os triggers de uma tabela
-- ALTER TABLE public.clientes DISABLE TRIGGER ALL;
-- ALTER TABLE public.clientes ENABLE  TRIGGER ALL;

-- Remove trigger
-- DROP TRIGGER IF EXISTS trg_clientes_atualizado_em ON public.clientes;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ Trigger de timestamp automático (BEFORE UPDATE)
-- ✓ Trigger de auditoria com JSONB (AFTER INSERT/UPDATE/DELETE)
-- ✓ SECURITY DEFINER para triggers de segurança
-- ✓ row_to_json(), TG_OP, TG_TABLE_NAME, OLD, NEW
-- ✓ Trigger de validação de negócio (impede retrocesso de status)
-- ✓ Trigger de estoque (atualização automática)
-- ✓ INSTEAD OF trigger em VIEWS
-- ✓ Habilitar/desabilitar triggers (para cargas massivas)
-- =============================================================================
