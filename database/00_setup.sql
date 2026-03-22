-- =============================================================================
-- ARQUIVO: 00_setup.sql
-- OBJETIVO: Criar o banco de dados e o schema base que será usado em todos
--           os módulos do curso. Execute este arquivo PRIMEIRO, antes de
--           qualquer outro script.
-- BANCO: PostgreSQL 14+  (adaptações para MySQL/SQL Server nas notas abaixo)
-- AUTOR: Curso SQL para Engenharia de Dados
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. CRIAÇÃO DO BANCO DE DADOS
--    No PostgreSQL, você precisa estar conectado ao banco 'postgres' (padrão)
--    para criar um novo banco. Execute via psql ou pgAdmin.
-- -----------------------------------------------------------------------------

-- Cria o banco de dados somente se ele não existir
-- NOTA: Em MySQL use: CREATE DATABASE IF NOT EXISTS engenharia_dados;
-- NOTA: Em SQL Server use: IF NOT EXISTS (SELECT * FROM sys.databases WHERE name = 'engenharia_dados') CREATE DATABASE engenharia_dados;
CREATE DATABASE engenharia_dados
    WITH
    OWNER     = postgres          -- usuário dono do banco
    ENCODING  = 'UTF8'            -- codificação de caracteres (suporta acentos)
    LC_COLLATE = 'pt_BR.UTF-8'   -- ordenação em português (alfabeto, acentos)
    LC_CTYPE   = 'pt_BR.UTF-8'   -- classificação de caracteres
    TEMPLATE  = template0         -- template limpo (necessário para LC_COLLATE customizado)
    CONNECTION LIMIT = -1;        -- sem limite de conexões simultâneas

-- Comentário descritivo no banco (boa prática de documentação)
COMMENT ON DATABASE engenharia_dados IS
    'Banco de dados do curso SQL para Engenharia de Dados — uso educacional.';

-- -----------------------------------------------------------------------------
-- 2. CONEXÃO AO BANCO CRIADO
--    No psql, use: \c engenharia_dados
--    No pgAdmin, abra uma query window conectada ao banco engenharia_dados.
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 3. CRIAÇÃO DE SCHEMAS (namespaces lógicos dentro do banco)
--    Schemas organizam objetos relacionados, como "pastas" dentro do banco.
--    Isso evita conflito de nomes e facilita controle de acesso por equipe.
-- -----------------------------------------------------------------------------

-- Schema para dados brutos (Raw / Landing Zone)
CREATE SCHEMA IF NOT EXISTS raw
    AUTHORIZATION postgres;

COMMENT ON SCHEMA raw IS
    'Camada de dados brutos — dados ingeridos sem transformação (Landing Zone).';

-- Schema para dados transformados (Staging / Silver)
CREATE SCHEMA IF NOT EXISTS staging
    AUTHORIZATION postgres;

COMMENT ON SCHEMA staging IS
    'Camada de staging — dados limpos e padronizados, prontos para carga no DW.';

-- Schema para o Data Warehouse (Gold / DW)
CREATE SCHEMA IF NOT EXISTS dw
    AUTHORIZATION postgres;

COMMENT ON SCHEMA dw IS
    'Camada de Data Warehouse — tabelas fato e dimensão prontas para análise.';

-- Schema para utilitários e funções auxiliares
CREATE SCHEMA IF NOT EXISTS util
    AUTHORIZATION postgres;

COMMENT ON SCHEMA util IS
    'Funções, procedures e utilitários de suporte ao pipeline de dados.';

-- -----------------------------------------------------------------------------
-- 4. EXTENSÕES ÚTEIS (somente PostgreSQL)
--    Extensões adicionam funcionalidades extras ao banco.
-- -----------------------------------------------------------------------------

-- uuid-ossp: geração de IDs únicos universais (UUID)
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- pg_trgm: busca por similaridade de texto (trigrams)
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- tablefunc: funções de tabela cruzada (PIVOT)
CREATE EXTENSION IF NOT EXISTS "tablefunc";

-- -----------------------------------------------------------------------------
-- 5. CONFIGURAÇÕES DE SESSÃO (boas práticas)
-- -----------------------------------------------------------------------------

-- Define timezone padrão (evita bugs com datas/horas em pipelines)
SET timezone = 'America/Sao_Paulo';

-- Define o schema de busca padrão (search_path)
-- O banco vai procurar objetos nesta ordem: public → staging → dw
SET search_path TO public, staging, dw, raw, util;

-- -----------------------------------------------------------------------------
-- 6. VERIFICAÇÃO FINAL
--    Execute estas queries para confirmar que tudo foi criado corretamente.
-- -----------------------------------------------------------------------------

-- Lista todos os schemas criados
SELECT schema_name, schema_owner
FROM information_schema.schemata
WHERE schema_name IN ('raw', 'staging', 'dw', 'util', 'public')
ORDER BY schema_name;

-- Lista extensões instaladas
SELECT extname AS extensao, extversion AS versao
FROM pg_extension
ORDER BY extname;

-- =============================================================================
-- FIM DO SCRIPT DE SETUP
-- Próximo passo: execute os scripts da pasta 01-fundamentos/01-ddl/
-- =============================================================================
