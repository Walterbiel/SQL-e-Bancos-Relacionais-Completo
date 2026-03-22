-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 01_create_tables.sql
-- TEMA: DDL — Data Definition Language (Linguagem de Definição de Dados)
-- TÓPICO: CREATE TABLE — criação de tabelas e seus componentes
-- =============================================================================
-- DDL são os comandos que DEFINEM a estrutura do banco de dados.
-- Eles criam, alteram e removem objetos (tabelas, índices, schemas, etc.).
-- DDL provoca COMMIT automático — não pode ser desfeito com ROLLBACK.
-- Comandos DDL: CREATE, ALTER, DROP, TRUNCATE, RENAME, COMMENT
-- =============================================================================

-- =============================================================================
-- PARTE 1: TIPOS DE DADOS MAIS USADOS
-- =============================================================================
-- Antes de criar tabelas, é essencial escolher o tipo de dado correto.
-- Tipos errados causam: desperdício de espaço, erros de validação,
-- problemas de performance e bugs difíceis de rastrear.

/*
CATEGORIA         TIPO                    DESCRIÇÃO
─────────────────────────────────────────────────────────────────────────────
Inteiros          SMALLINT                -32.768 a 32.767 (2 bytes)
                  INTEGER / INT           -2.1bi a 2.1bi  (4 bytes)
                  BIGINT                  -9.2 quatrilhões (8 bytes)
                  SERIAL                  INTEGER auto-incrementado
                  BIGSERIAL               BIGINT auto-incrementado

Decimais          NUMERIC(p,s)            Precisão exata — p dígitos, s decimais
                  DECIMAL(p,s)            Alias de NUMERIC
                  REAL                    Ponto flutuante 6 dígitos (impreciso!)
                  DOUBLE PRECISION        Ponto flutuante 15 dígitos (impreciso!)

Texto             CHAR(n)                 Texto de tamanho FIXO, preenchido com espaços
                  VARCHAR(n)              Texto de tamanho variável até n caracteres
                  TEXT                    Texto sem limite de tamanho

Data/Hora         DATE                    Apenas data: 2024-01-15
                  TIME                    Apenas hora: 14:30:00
                  TIMESTAMP               Data + hora sem timezone
                  TIMESTAMPTZ             Data + hora COM timezone (recomendado)
                  INTERVAL                Duração: '2 hours', '3 days'

Booleano          BOOLEAN                 TRUE / FALSE / NULL

UUID              UUID                    Identificador único universal (128 bits)

JSON              JSON                    JSON armazenado como texto
                  JSONB                   JSON armazenado binário (indexável, mais rápido)

Arrays            INTEGER[]               Array de inteiros
                  TEXT[]                  Array de textos

Binário           BYTEA                   Dados binários (imagens, arquivos)
─────────────────────────────────────────────────────────────────────────────
REGRAS DE OURO:
  → Use NUMERIC para dinheiro. NUNCA use FLOAT/REAL para valores monetários.
  → Use TIMESTAMPTZ (com timezone) em sistemas multi-timezone ou APIs.
  → Use TEXT ao invés de VARCHAR sem limite definido.
  → Use BIGINT para IDs de tabelas com alto volume (logs, eventos, clicks).
  → Use UUID para IDs de sistemas distribuídos (microserviços, APIs REST).
*/

-- =============================================================================
-- PARTE 2: CRIAÇÃO DE TABELA — SINTAXE COMPLETA
-- =============================================================================

-- Sintaxe básica:
-- CREATE TABLE [IF NOT EXISTS] nome_tabela (
--     coluna1   TIPO   [CONSTRAINTS],
--     coluna2   TIPO   [CONSTRAINTS],
--     ...
--     [CONSTRAINTS DE TABELA]
-- );

-- IF NOT EXISTS: não gera erro se a tabela já existir (útil em scripts repetíveis)

-- Exemplo 1: Tabela simples de departamentos
CREATE TABLE IF NOT EXISTS public.departamentos (
    -- PRIMARY KEY: identifica unicamente cada linha
    -- SERIAL: auto-incrementa (equivale a INTEGER com SEQUENCE embutida)
    departamento_id   SERIAL        PRIMARY KEY,

    -- NOT NULL: obriga o preenchimento do campo
    -- VARCHAR(100): texto de até 100 caracteres
    nome              VARCHAR(100)  NOT NULL,

    -- UNIQUE: garante que não existam dois registros com o mesmo valor
    codigo            VARCHAR(10)   NOT NULL UNIQUE,

    -- NULL permitido por padrão (sem NOT NULL)
    descricao         TEXT,

    -- DEFAULT: valor padrão quando não informado na inserção
    -- NOW(): função que retorna data/hora atual
    ativo             BOOLEAN       NOT NULL DEFAULT TRUE,
    criado_em         TIMESTAMP     NOT NULL DEFAULT NOW()
);

-- Adicionar descrição à tabela (boa prática de documentação)
COMMENT ON TABLE public.departamentos IS
    'Departamentos da empresa. Cada funcionário pertence a um departamento.';

COMMENT ON COLUMN public.departamentos.codigo IS
    'Código único do departamento (ex: TI, RH, FIN).';

-- =============================================================================
-- PARTE 3: TIPOS DE CONSTRAINTS (RESTRIÇÕES)
-- =============================================================================
-- Constraints garantem a integridade dos dados.
-- Podem ser definidas na coluna (inline) ou ao final da tabela (table constraint).

-- Exemplo 2: Tabela de funcionários com todas as constraints explicadas
CREATE TABLE IF NOT EXISTS public.funcionarios (
    -- ─── PRIMARY KEY ─────────────────────────────────────────────────────
    -- Garante unicidade e não-nulidade. Cria índice automaticamente.
    funcionario_id    SERIAL         PRIMARY KEY,

    -- ─── NOT NULL ────────────────────────────────────────────────────────
    -- Campo obrigatório — não aceita NULL
    nome              VARCHAR(200)   NOT NULL,

    -- ─── UNIQUE ──────────────────────────────────────────────────────────
    -- Permite NULL, mas se preenchido, deve ser único
    email             VARCHAR(254)   NOT NULL UNIQUE,
    cpf               CHAR(11)       UNIQUE,           -- CHAR(11): exatamente 11 caracteres

    -- ─── FOREIGN KEY (inline) ────────────────────────────────────────────
    -- Garante que o valor exista na tabela referenciada
    -- ON DELETE RESTRICT: impede exclusão do departamento se houver funcionários
    -- ON DELETE CASCADE: excluiria funcionários junto com o departamento
    -- ON DELETE SET NULL: setaria departamento_id como NULL ao excluir
    departamento_id   INT            REFERENCES public.departamentos(departamento_id)
                                         ON DELETE RESTRICT
                                         ON UPDATE CASCADE,

    -- ─── CHECK ───────────────────────────────────────────────────────────
    -- Valida um critério lógico. Rejeita valores que não satisfaçam a condição.
    salario           NUMERIC(12,2)  NOT NULL CHECK (salario > 0),
    data_admissao     DATE           NOT NULL DEFAULT CURRENT_DATE,
    data_demissao     DATE,

    -- CHECK com múltiplas colunas (constraint de tabela — definida ao final)
    -- genero aceita apenas os valores listados
    genero            CHAR(1)        CHECK (genero IN ('M','F','O','N')),
    cargo             VARCHAR(100)   NOT NULL,
    nivel             VARCHAR(20)    CHECK (nivel IN ('junior','pleno','senior','especialista','gerente')),

    -- ─── DEFAULT ─────────────────────────────────────────────────────────
    ativo             BOOLEAN        NOT NULL DEFAULT TRUE,
    criado_em         TIMESTAMP      NOT NULL DEFAULT NOW(),
    atualizado_em     TIMESTAMP      NOT NULL DEFAULT NOW(),

    -- ─── CONSTRAINT DE TABELA (table-level constraint) ───────────────────
    -- Permite nomear a constraint (facilita mensagens de erro e ALTER TABLE)
    -- CHECK de tabela pode comparar múltiplas colunas
    CONSTRAINT chk_datas_funcionario
        CHECK (data_demissao IS NULL OR data_demissao > data_admissao),

    -- UNIQUE composto: a combinação de (email, departamento_id) deve ser única
    -- (raramente necessário, mas exemplifica composite unique)
    CONSTRAINT uq_funcionario_email_dept
        UNIQUE (email, departamento_id)
);

COMMENT ON TABLE public.funcionarios IS
    'Quadro de funcionários. Relacionado a departamentos.';

-- =============================================================================
-- PARTE 4: CHAVE PRIMÁRIA COMPOSTA
-- =============================================================================
-- Quando nenhuma coluna isolada identifica unicamente a linha,
-- usamos uma PK composta (combinação de colunas).

CREATE TABLE IF NOT EXISTS public.funcionario_habilidades (
    -- Não há ID próprio — a PK é composta pelas duas FKs
    funcionario_id    INT            NOT NULL REFERENCES public.funcionarios(funcionario_id),
    habilidade        VARCHAR(100)   NOT NULL,
    nivel_proficiencia VARCHAR(20)   CHECK (nivel_proficiencia IN ('basico','intermediario','avancado')),
    certificado       BOOLEAN        DEFAULT FALSE,
    obtido_em         DATE,

    -- Chave primária composta declarada como constraint de tabela
    PRIMARY KEY (funcionario_id, habilidade)
);

COMMENT ON TABLE public.funcionario_habilidades IS
    'Relação N:N de funcionários e habilidades. PK composta.';

-- =============================================================================
-- PARTE 5: TABELA COM UUID COMO CHAVE PRIMÁRIA
-- =============================================================================
-- UUIDs são ideais para sistemas distribuídos, APIs e microserviços,
-- pois podem ser gerados pelo cliente sem depender do banco.
-- Desvantagem: são maiores (16 bytes) e menos legíveis que INT.

CREATE TABLE IF NOT EXISTS public.tokens_acesso (
    -- uuid_generate_v4(): gera UUID aleatório (requer extensão uuid-ossp)
    token_id       UUID            PRIMARY KEY DEFAULT uuid_generate_v4(),
    funcionario_id INT             NOT NULL REFERENCES public.funcionarios(funcionario_id),
    token_hash     TEXT            NOT NULL UNIQUE,     -- hash do token (nunca armazene em texto puro!)
    expira_em      TIMESTAMPTZ     NOT NULL,
    revogado       BOOLEAN         DEFAULT FALSE,
    criado_em      TIMESTAMPTZ     DEFAULT NOW()
);

COMMENT ON TABLE public.tokens_acesso IS
    'Tokens de autenticação de funcionários. UUID como PK.';

-- =============================================================================
-- PARTE 6: TABELA COM COLUNA GERADA (COMPUTED COLUMN)
-- =============================================================================
-- Colunas calculadas automaticamente a partir de outras colunas.
-- GENERATED ALWAYS AS (...) STORED: persiste o valor no disco (PostgreSQL 12+)

CREATE TABLE IF NOT EXISTS public.produtos_preco (
    produto_id     INT             PRIMARY KEY REFERENCES public.produtos(produto_id),
    preco_custo    NUMERIC(12,2)   NOT NULL CHECK (preco_custo > 0),
    margem_pct     NUMERIC(5,2)    NOT NULL DEFAULT 30.00,  -- margem em %
    preco_venda    NUMERIC(12,2)   GENERATED ALWAYS AS
                       -- fórmula: custo * (1 + margem/100)
                       (ROUND(preco_custo * (1 + margem_pct / 100.0), 2)) STORED,
    atualizado_em  TIMESTAMP       DEFAULT NOW()
);

COMMENT ON COLUMN public.produtos_preco.preco_venda IS
    'Coluna calculada: preco_custo * (1 + margem_pct/100). Não pode ser inserida diretamente.';

-- =============================================================================
-- PARTE 7: TABELA PARTICIONADA (introdução — detalhes no módulo 04)
-- =============================================================================
-- Particionamento divide fisicamente uma tabela grande em partes menores.
-- Aqui mostramos a criação — os detalhes de particionamento ficam no módulo 04.

CREATE TABLE IF NOT EXISTS public.logs_sistema (
    log_id         BIGSERIAL,
    nivel          VARCHAR(10)     NOT NULL CHECK (nivel IN ('DEBUG','INFO','WARN','ERROR','FATAL')),
    mensagem       TEXT            NOT NULL,
    servico        VARCHAR(100),
    criado_em      TIMESTAMPTZ     NOT NULL DEFAULT NOW()
    -- Nota: a PK em tabelas particionadas deve incluir a coluna de partição
) PARTITION BY RANGE (criado_em);   -- particiona por intervalo de data

-- Cria partições mensais (cada mês é uma tabela separada fisicamente)
CREATE TABLE IF NOT EXISTS public.logs_sistema_2024_01
    PARTITION OF public.logs_sistema
    FOR VALUES FROM ('2024-01-01') TO ('2024-02-01');

CREATE TABLE IF NOT EXISTS public.logs_sistema_2024_02
    PARTITION OF public.logs_sistema
    FOR VALUES FROM ('2024-02-01') TO ('2024-03-01');

CREATE TABLE IF NOT EXISTS public.logs_sistema_2024_03
    PARTITION OF public.logs_sistema
    FOR VALUES FROM ('2024-03-01') TO ('2024-04-01');

COMMENT ON TABLE public.logs_sistema IS
    'Logs do sistema particionados por mês (RANGE em criado_em).';

-- =============================================================================
-- PARTE 8: VERIFICAÇÃO — LISTANDO TABELAS CRIADAS
-- =============================================================================

-- Lista tabelas no schema public com seus comentários
SELECT
    t.table_name                    AS tabela,
    obj_description(
        (quote_ident(t.table_schema) || '.' || quote_ident(t.table_name))::regclass
    )                               AS comentario
FROM information_schema.tables t
WHERE t.table_schema = 'public'
  AND t.table_type   = 'BASE TABLE'
ORDER BY t.table_name;

-- Lista colunas de uma tabela específica (exemplo: funcionarios)
SELECT
    column_name                     AS coluna,
    data_type                       AS tipo,
    character_maximum_length        AS tamanho_max,
    is_nullable                     AS aceita_null,
    column_default                  AS valor_padrao
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name   = 'funcionarios'
ORDER BY ordinal_position;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ Tipos de dados e quando usar cada um
-- ✓ CREATE TABLE com IF NOT EXISTS
-- ✓ Constraints: PRIMARY KEY, NOT NULL, UNIQUE, FOREIGN KEY, CHECK, DEFAULT
-- ✓ Constraints inline vs. constraints de tabela (com nome)
-- ✓ Chave primária composta
-- ✓ UUID como chave primária
-- ✓ Colunas geradas (GENERATED ALWAYS AS)
-- ✓ Tabelas particionadas (introdução)
-- ✓ COMMENT ON TABLE / COLUMN (documentação no banco)
-- =============================================================================
-- Próximo arquivo: 02_alter_tables.sql
-- =============================================================================
