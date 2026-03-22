-- =============================================================================
-- ARQUIVO: schema_completo.sql
-- OBJETIVO: Criar todas as tabelas do banco de dados de exemplo (e-commerce)
--           usado ao longo de todo o curso. Este schema simula um sistema
--           real de e-commerce com dados de pedidos, produtos, clientes e
--           fornecedores — contexto familiar e didático.
-- PRÉ-REQUISITO: Execute 00_setup.sql antes deste script.
-- =============================================================================

-- Conectar ao banco correto antes de executar
-- \c engenharia_dados  (no psql)

-- =============================================================================
-- SEÇÃO 1: TABELAS DE DOMÍNIO / LOOKUP (dados de referência)
--          São tabelas pequenas com valores fixos usados em outras tabelas.
-- =============================================================================

-- Tabela de categorias de produtos
CREATE TABLE IF NOT EXISTS public.categorias (
    categoria_id   SERIAL          PRIMARY KEY,    -- identificador único auto-incrementado
    nome           VARCHAR(100)    NOT NULL,        -- nome da categoria
    descricao      TEXT,                            -- descrição longa (opcional)
    ativa          BOOLEAN         DEFAULT TRUE,    -- flag de registro ativo/inativo
    criado_em      TIMESTAMP       DEFAULT NOW()    -- timestamp de criação do registro
);

COMMENT ON TABLE  public.categorias              IS 'Categorias de produtos do catálogo.';
COMMENT ON COLUMN public.categorias.ativa        IS 'FALSE = categoria desativada (soft delete).';

-- Tabela de regiões / zonas geográficas
CREATE TABLE IF NOT EXISTS public.regioes (
    regiao_id      SERIAL          PRIMARY KEY,
    nome           VARCHAR(50)     NOT NULL,         -- ex: Sudeste, Nordeste
    uf_siglas      TEXT[],                           -- array de UFs: {'SP','RJ','MG'}
    criado_em      TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE public.regioes IS 'Regiões geográficas do Brasil.';

-- Tabela de status de pedido (domínio controlado)
CREATE TABLE IF NOT EXISTS public.status_pedido (
    status_id      SERIAL          PRIMARY KEY,
    codigo         VARCHAR(30)     NOT NULL UNIQUE,  -- ex: AGUARDANDO_PAGAMENTO
    descricao      VARCHAR(200)    NOT NULL,
    ordem          SMALLINT        NOT NULL           -- ordem lógica do status no fluxo
);

COMMENT ON TABLE public.status_pedido IS 'Domínio de estados possíveis de um pedido.';

-- =============================================================================
-- SEÇÃO 2: TABELAS PRINCIPAIS (entidades centrais do negócio)
-- =============================================================================

-- Tabela de clientes
CREATE TABLE IF NOT EXISTS public.clientes (
    cliente_id     SERIAL          PRIMARY KEY,
    nome           VARCHAR(200)    NOT NULL,
    email          VARCHAR(254)    NOT NULL UNIQUE,   -- max RFC 5321
    cpf            CHAR(11)        UNIQUE,             -- somente dígitos, sem máscara
    telefone       VARCHAR(20),
    data_nascimento DATE,
    genero         CHAR(1)         CHECK (genero IN ('M','F','O','N')),
                                                       -- M=Masc, F=Fem, O=Outro, N=Não informado
    regiao_id      INT             REFERENCES public.regioes(regiao_id),
    cidade         VARCHAR(100),
    uf             CHAR(2),
    cep            CHAR(8),                            -- somente dígitos
    ativo          BOOLEAN         DEFAULT TRUE,
    criado_em      TIMESTAMP       DEFAULT NOW(),
    atualizado_em  TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE  public.clientes           IS 'Clientes cadastrados na plataforma.';
COMMENT ON COLUMN public.clientes.cpf       IS 'CPF sem formatação — apenas 11 dígitos numéricos.';
COMMENT ON COLUMN public.clientes.genero    IS 'M=Masculino, F=Feminino, O=Outro, N=Não informado.';

-- Tabela de fornecedores
CREATE TABLE IF NOT EXISTS public.fornecedores (
    fornecedor_id  SERIAL          PRIMARY KEY,
    razao_social   VARCHAR(300)    NOT NULL,
    nome_fantasia  VARCHAR(200),
    cnpj           CHAR(14)        UNIQUE,             -- somente dígitos
    email          VARCHAR(254),
    telefone       VARCHAR(20),
    uf             CHAR(2),
    cidade         VARCHAR(100),
    ativo          BOOLEAN         DEFAULT TRUE,
    criado_em      TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE public.fornecedores IS 'Fornecedores e parceiros de estoque.';

-- Tabela de produtos
CREATE TABLE IF NOT EXISTS public.produtos (
    produto_id     SERIAL          PRIMARY KEY,
    nome           VARCHAR(300)    NOT NULL,
    descricao      TEXT,
    sku            VARCHAR(50)     UNIQUE,             -- Stock Keeping Unit (código único de item)
    categoria_id   INT             NOT NULL REFERENCES public.categorias(categoria_id),
    fornecedor_id  INT             REFERENCES public.fornecedores(fornecedor_id),
    preco_custo    NUMERIC(12,2)   CHECK (preco_custo >= 0),
    preco_venda    NUMERIC(12,2)   NOT NULL CHECK (preco_venda > 0),
    estoque_atual  INT             DEFAULT 0 CHECK (estoque_atual >= 0),
    estoque_minimo INT             DEFAULT 5,          -- gatilho para reposição
    peso_kg        NUMERIC(8,3),                       -- peso em quilogramas
    ativo          BOOLEAN         DEFAULT TRUE,
    criado_em      TIMESTAMP       DEFAULT NOW(),
    atualizado_em  TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE  public.produtos              IS 'Catálogo de produtos disponíveis para venda.';
COMMENT ON COLUMN public.produtos.sku          IS 'Código único do produto no estoque (Stock Keeping Unit).';
COMMENT ON COLUMN public.produtos.preco_custo  IS 'Custo de aquisição junto ao fornecedor.';
COMMENT ON COLUMN public.produtos.preco_venda  IS 'Preço cobrado do cliente final.';

-- Tabela de pedidos (cabeçalho)
CREATE TABLE IF NOT EXISTS public.pedidos (
    pedido_id      SERIAL          PRIMARY KEY,
    cliente_id     INT             NOT NULL REFERENCES public.clientes(cliente_id),
    status_id      INT             NOT NULL REFERENCES public.status_pedido(status_id),
    data_pedido    TIMESTAMP       NOT NULL DEFAULT NOW(),
    data_entrega   TIMESTAMP,                          -- NULL = ainda não entregue
    valor_subtotal NUMERIC(14,2)   NOT NULL DEFAULT 0,
    desconto       NUMERIC(14,2)   DEFAULT 0,
    valor_frete    NUMERIC(10,2)   DEFAULT 0,
    valor_total    NUMERIC(14,2)   GENERATED ALWAYS AS
                       (valor_subtotal - desconto + valor_frete) STORED,
                                                       -- coluna calculada automaticamente
    canal_venda    VARCHAR(50),                        -- ex: 'app', 'site', 'marketplace'
    observacoes    TEXT,
    criado_em      TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE  public.pedidos              IS 'Cabeçalho dos pedidos de venda.';
COMMENT ON COLUMN public.pedidos.valor_total  IS 'Coluna computada: subtotal - desconto + frete.';
COMMENT ON COLUMN public.pedidos.canal_venda  IS 'Canal de origem do pedido (app, site, loja física).';

-- Tabela de itens do pedido (detalhe / linha)
CREATE TABLE IF NOT EXISTS public.itens_pedido (
    item_id        SERIAL          PRIMARY KEY,
    pedido_id      INT             NOT NULL REFERENCES public.pedidos(pedido_id),
    produto_id     INT             NOT NULL REFERENCES public.produtos(produto_id),
    quantidade     INT             NOT NULL CHECK (quantidade > 0),
    preco_unitario NUMERIC(12,2)   NOT NULL,           -- preço no momento da compra (histórico)
    desconto_item  NUMERIC(12,2)   DEFAULT 0,
    subtotal       NUMERIC(14,2)   GENERATED ALWAYS AS
                       (quantidade * preco_unitario - desconto_item) STORED,
    UNIQUE (pedido_id, produto_id)                     -- um produto uma vez por pedido
);

COMMENT ON TABLE  public.itens_pedido              IS 'Linhas de produto de cada pedido.';
COMMENT ON COLUMN public.itens_pedido.preco_unitario IS 'Preço snapshot no momento da venda (imutável).';

-- Tabela de pagamentos
CREATE TABLE IF NOT EXISTS public.pagamentos (
    pagamento_id   SERIAL          PRIMARY KEY,
    pedido_id      INT             NOT NULL REFERENCES public.pedidos(pedido_id),
    metodo         VARCHAR(50)     NOT NULL,            -- ex: 'cartao_credito', 'pix', 'boleto'
    valor          NUMERIC(14,2)   NOT NULL,
    parcelas       SMALLINT        DEFAULT 1,
    status         VARCHAR(30)     DEFAULT 'pendente'
                       CHECK (status IN ('pendente','aprovado','recusado','estornado')),
    data_pagamento TIMESTAMP,
    gateway_id     VARCHAR(100),                       -- ID de transação no gateway externo
    criado_em      TIMESTAMP       DEFAULT NOW()
);

COMMENT ON TABLE public.pagamentos IS 'Registro de pagamentos vinculados aos pedidos.';

-- =============================================================================
-- SEÇÃO 3: TABELAS DE LOG E AUDITORIA
-- =============================================================================

-- Log de alterações em pedidos (auditoria)
CREATE TABLE IF NOT EXISTS public.log_pedidos (
    log_id         BIGSERIAL       PRIMARY KEY,        -- BIGSERIAL para volumes altos
    pedido_id      INT             NOT NULL,
    status_anterior INT,
    status_novo    INT             NOT NULL,
    alterado_por   VARCHAR(100),                       -- usuário ou sistema que alterou
    alterado_em    TIMESTAMP       DEFAULT NOW(),
    observacao     TEXT
);

COMMENT ON TABLE public.log_pedidos IS 'Histórico de mudanças de status dos pedidos (auditoria).';

-- =============================================================================
-- SEÇÃO 4: DADOS INICIAIS (SEED)
--          Insere dados básicos necessários para o funcionamento do sistema.
-- =============================================================================

-- Status de pedido (ordem do fluxo de negócio)
INSERT INTO public.status_pedido (codigo, descricao, ordem) VALUES
    ('AGUARDANDO_PAGAMENTO', 'Pedido criado, aguardando confirmação de pagamento', 1),
    ('PAGAMENTO_APROVADO',   'Pagamento confirmado pelo gateway',                  2),
    ('EM_SEPARACAO',         'Itens sendo separados no estoque',                   3),
    ('ENVIADO',              'Pedido enviado para transportadora',                  4),
    ('ENTREGUE',             'Pedido entregue ao cliente',                          5),
    ('CANCELADO',            'Pedido cancelado',                                    6),
    ('DEVOLVIDO',            'Pedido devolvido pelo cliente',                       7)
ON CONFLICT DO NOTHING;

-- Regiões do Brasil
INSERT INTO public.regioes (nome, uf_siglas) VALUES
    ('Norte',         ARRAY['AM','PA','AC','RO','RR','AP','TO']),
    ('Nordeste',      ARRAY['MA','PI','CE','RN','PB','PE','AL','SE','BA']),
    ('Centro-Oeste',  ARRAY['MT','MS','GO','DF']),
    ('Sudeste',       ARRAY['SP','RJ','MG','ES']),
    ('Sul',           ARRAY['PR','SC','RS'])
ON CONFLICT DO NOTHING;

-- Categorias de produtos
INSERT INTO public.categorias (nome, descricao) VALUES
    ('Eletrônicos',    'Smartphones, notebooks, tablets e acessórios'),
    ('Informática',    'Computadores, periféricos e componentes'),
    ('Casa e Jardim',  'Móveis, decoração e utensílios domésticos'),
    ('Moda',           'Roupas, calçados e acessórios de moda'),
    ('Esportes',       'Equipamentos e artigos esportivos'),
    ('Livros',         'Livros físicos e digitais'),
    ('Alimentos',      'Alimentos, bebidas e suplementos')
ON CONFLICT DO NOTHING;

-- =============================================================================
-- SEÇÃO 5: ÍNDICES BÁSICOS (performance mínima)
--          Índices nas colunas mais consultadas (FKs e filtros comuns)
-- =============================================================================

CREATE INDEX IF NOT EXISTS idx_produtos_categoria  ON public.produtos(categoria_id);
CREATE INDEX IF NOT EXISTS idx_produtos_fornecedor ON public.produtos(fornecedor_id);
CREATE INDEX IF NOT EXISTS idx_pedidos_cliente     ON public.pedidos(cliente_id);
CREATE INDEX IF NOT EXISTS idx_pedidos_status      ON public.pedidos(status_id);
CREATE INDEX IF NOT EXISTS idx_pedidos_data        ON public.pedidos(data_pedido);
CREATE INDEX IF NOT EXISTS idx_itens_pedido        ON public.itens_pedido(pedido_id);
CREATE INDEX IF NOT EXISTS idx_itens_produto       ON public.itens_pedido(produto_id);
CREATE INDEX IF NOT EXISTS idx_pagamentos_pedido   ON public.pagamentos(pedido_id);

-- =============================================================================
-- VERIFICAÇÃO FINAL
-- =============================================================================

-- Lista todas as tabelas criadas com número de colunas
SELECT
    table_schema                  AS schema,
    table_name                    AS tabela,
    COUNT(column_name)            AS qtd_colunas
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN (
      'categorias','regioes','status_pedido',
      'clientes','fornecedores','produtos',
      'pedidos','itens_pedido','pagamentos','log_pedidos'
  )
GROUP BY table_schema, table_name
ORDER BY table_name;

-- =============================================================================
-- FIM DO SCRIPT DE SCHEMA
-- =============================================================================
