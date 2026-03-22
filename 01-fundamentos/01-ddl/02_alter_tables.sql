-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 02_alter_tables.sql
-- TEMA: DDL — ALTER TABLE
-- OBJETIVO: Modificar tabelas existentes sem recriá-las.
--           Essencial em ambientes de produção onde dados não podem ser perdidos.
-- =============================================================================
-- O ALTER TABLE permite:
--   → Adicionar / remover / renomear colunas
--   → Alterar tipo de dados de uma coluna
--   → Adicionar / remover constraints
--   → Renomear a tabela
--   → Alterar valores default
-- =============================================================================

-- =============================================================================
-- PARTE 1: ADICIONAR COLUNA (ADD COLUMN)
-- =============================================================================

-- Adiciona coluna de LinkedIn ao cadastro de funcionários
-- NULL por padrão (não quebra linhas existentes)
ALTER TABLE public.funcionarios
    ADD COLUMN IF NOT EXISTS linkedin_url VARCHAR(300);

-- Adiciona coluna com valor default (todas as linhas existentes recebem o default)
ALTER TABLE public.funcionarios
    ADD COLUMN IF NOT EXISTS aceita_comunicados BOOLEAN NOT NULL DEFAULT TRUE;

-- Adiciona mais de uma coluna de uma vez
ALTER TABLE public.clientes
    ADD COLUMN IF NOT EXISTS pontos_fidelidade  INT       DEFAULT 0,
    ADD COLUMN IF NOT EXISTS nivel_fidelidade   VARCHAR(20) DEFAULT 'bronze'
        CHECK (nivel_fidelidade IN ('bronze','prata','ouro','platina','diamante'));

COMMENT ON COLUMN public.clientes.pontos_fidelidade IS
    'Pontos acumulados no programa de fidelidade.';

-- =============================================================================
-- PARTE 2: REMOVER COLUNA (DROP COLUMN)
-- =============================================================================
-- ATENÇÃO: DROP COLUMN é IRREVERSÍVEL em produção!
-- Sempre faça backup antes ou use "soft delete" (coluna is_deleted).

-- Remove coluna simples
-- IF EXISTS: não gera erro se a coluna não existir
ALTER TABLE public.funcionarios
    DROP COLUMN IF EXISTS linkedin_url;

-- Remove coluna que possui dependências (views, índices)
-- CASCADE remove automaticamente os objetos dependentes
-- RESTRICT (padrão) — gera erro se houver dependências
-- ALTER TABLE public.funcionarios
--     DROP COLUMN nome CASCADE;   -- CUIDADO: use com consciência

-- =============================================================================
-- PARTE 3: RENOMEAR COLUNA (RENAME COLUMN)
-- =============================================================================

-- Renomeia a coluna mantendo todos os dados intactos
ALTER TABLE public.funcionarios
    RENAME COLUMN aceita_comunicados TO aceita_marketing;

-- =============================================================================
-- PARTE 4: ALTERAR TIPO DE DADO (ALTER COLUMN TYPE)
-- =============================================================================
-- Ampliar um tipo é seguro (ex: VARCHAR(50) → VARCHAR(200)).
-- Reduzir ou mudar o tipo pode falhar se os dados existentes não forem compatíveis.

-- Amplia tamanho de VARCHAR (operação segura)
ALTER TABLE public.funcionarios
    ALTER COLUMN cargo TYPE VARCHAR(200);

-- Altera tipo com conversão explícita (USING)
-- Converte a coluna de INTEGER para TEXT com cast
-- ALTER TABLE public.departamentos
--     ALTER COLUMN departamento_id TYPE TEXT USING departamento_id::TEXT;
-- ATENÇÃO: alterar PK/FK envolve recriar constraints — use com cuidado.

-- =============================================================================
-- PARTE 5: ALTERAR / REMOVER / SETAR VALOR DEFAULT
-- =============================================================================

-- Define um novo default para coluna existente
ALTER TABLE public.funcionarios
    ALTER COLUMN nivel SET DEFAULT 'junior';

-- Remove o default (coluna volta a não ter valor padrão)
ALTER TABLE public.funcionarios
    ALTER COLUMN nivel DROP DEFAULT;

-- =============================================================================
-- PARTE 6: GERENCIAR NOT NULL
-- =============================================================================

-- Torna a coluna obrigatória (todas as linhas devem ter valor antes de aplicar)
ALTER TABLE public.funcionarios
    ALTER COLUMN cargo SET NOT NULL;

-- Remove a obrigatoriedade (passa a aceitar NULL)
ALTER TABLE public.funcionarios
    ALTER COLUMN nivel DROP NOT NULL;

-- =============================================================================
-- PARTE 7: ADICIONAR CONSTRAINTS VIA ALTER TABLE
-- =============================================================================

-- Adiciona CHECK com nome descritivo
ALTER TABLE public.funcionarios
    ADD CONSTRAINT chk_salario_minimo
        CHECK (salario >= 1412.00);    -- salário mínimo 2024

-- Adiciona UNIQUE
ALTER TABLE public.funcionarios
    ADD CONSTRAINT uq_funcionario_cpf
        UNIQUE (cpf);

-- Adiciona FOREIGN KEY após criação da tabela
-- (útil quando as tabelas são criadas em ordens que geram dependência circular)
ALTER TABLE public.funcionarios
    ADD CONSTRAINT fk_funcionario_departamento
        FOREIGN KEY (departamento_id)
        REFERENCES public.departamentos(departamento_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE
        DEFERRABLE INITIALLY DEFERRED;
        -- DEFERRABLE: a constraint pode ser verificada no fim da transação
        -- útil para importações em lote onde a ordem de inserção importa

-- =============================================================================
-- PARTE 8: REMOVER CONSTRAINTS VIA ALTER TABLE
-- =============================================================================

-- Remove constraint pelo nome (por isso nomear constraints é importante!)
ALTER TABLE public.funcionarios
    DROP CONSTRAINT IF EXISTS chk_salario_minimo;

-- Para descobrir o nome de uma constraint:
SELECT
    conname        AS nome_constraint,
    contype        AS tipo,        -- p=PK, u=UNIQUE, f=FK, c=CHECK
    conrelid::regclass AS tabela
FROM pg_constraint
WHERE conrelid = 'public.funcionarios'::regclass
ORDER BY contype, conname;

-- =============================================================================
-- PARTE 9: RENOMEAR TABELA
-- =============================================================================

-- Renomeia a tabela (raramente necessário, mas existe)
ALTER TABLE public.funcionario_habilidades
    RENAME TO funcionario_competencias;

-- Desfaz o rename para manter consistência com o resto do curso
ALTER TABLE public.funcionario_competencias
    RENAME TO funcionario_habilidades;

-- =============================================================================
-- PARTE 10: MOVER TABELA ENTRE SCHEMAS
-- =============================================================================

-- Move a tabela para outro schema
-- ALTER TABLE public.logs_sistema SET SCHEMA raw;
-- Desfaz para manter consistência
-- ALTER TABLE raw.logs_sistema SET SCHEMA public;

-- =============================================================================
-- PARTE 11: EXEMPLO PRÁTICO — EVOLUÇÃO DE SCHEMA
-- =============================================================================
-- Simula a evolução de uma tabela ao longo do tempo (como acontece em produção).

-- Sprint 1: tabela básica já criada em 01_create_tables.sql

-- Sprint 2: time de produto pede campos de endereço completo
ALTER TABLE public.clientes
    ADD COLUMN IF NOT EXISTS endereco_logradouro  VARCHAR(300),
    ADD COLUMN IF NOT EXISTS endereco_numero       VARCHAR(20),
    ADD COLUMN IF NOT EXISTS endereco_complemento  VARCHAR(100),
    ADD COLUMN IF NOT EXISTS endereco_bairro       VARCHAR(100);

-- Sprint 3: percebem que cep está como CHAR(8) mas precisa aceitar formatos internacionais
-- Antes de alterar: verificar se há dados que não caberiam no novo tipo
SELECT cpf FROM public.clientes WHERE LENGTH(cpf) > 8 LIMIT 5;
-- Se retornar vazio, é seguro ampliar
ALTER TABLE public.clientes
    ALTER COLUMN cep TYPE VARCHAR(15);   -- agora suporta CEPs internacionais

-- Sprint 4: LGPD — precisamos anonimizar email (adiciona campo de anonimização)
ALTER TABLE public.clientes
    ADD COLUMN IF NOT EXISTS email_anonimizado BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS data_anonimizacao TIMESTAMP;

-- =============================================================================
-- VERIFICAÇÃO FINAL — ESTRUTURA ATUAL DAS TABELAS ALTERADAS
-- =============================================================================

-- Mostra todas as colunas da tabela funcionarios após as alterações
SELECT
    ordinal_position    AS ordem,
    column_name         AS coluna,
    data_type           AS tipo,
    character_maximum_length AS tamanho,
    is_nullable         AS nullable,
    column_default      AS default_valor
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name   = 'funcionarios'
ORDER BY ordinal_position;

-- Mostra todas as constraints da tabela clientes
SELECT
    conname                 AS constraint_nome,
    CASE contype
        WHEN 'p' THEN 'PRIMARY KEY'
        WHEN 'u' THEN 'UNIQUE'
        WHEN 'f' THEN 'FOREIGN KEY'
        WHEN 'c' THEN 'CHECK'
        WHEN 'n' THEN 'NOT NULL'
        ELSE contype::TEXT
    END                     AS tipo
FROM pg_constraint
WHERE conrelid = 'public.clientes'::regclass
ORDER BY contype, conname;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ ADD COLUMN — adicionar coluna (simples e com default)
-- ✓ DROP COLUMN — remover coluna (com cuidado em produção)
-- ✓ RENAME COLUMN — renomear coluna
-- ✓ ALTER COLUMN TYPE — alterar tipo de dado (com USING)
-- ✓ SET / DROP DEFAULT — controle de valor padrão
-- ✓ SET / DROP NOT NULL — controle de obrigatoriedade
-- ✓ ADD CONSTRAINT — adicionar CHECK, UNIQUE, FOREIGN KEY
-- ✓ DROP CONSTRAINT — remover constraint por nome
-- ✓ RENAME TABLE — renomear tabela
-- ✓ Exemplo de evolução de schema ao longo de sprints
-- =============================================================================
-- Próximo arquivo: 03_drop_tables.sql
-- =============================================================================
