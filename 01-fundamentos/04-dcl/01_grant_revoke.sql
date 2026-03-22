-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 01_grant_revoke.sql
-- TEMA: DCL — Data Control Language (Linguagem de Controle de Dados)
-- =============================================================================
-- DCL controla QUEM pode fazer O QUÊ no banco de dados.
-- Comandos: GRANT (conceder), REVOKE (revogar)
-- Fundamental para: segurança, conformidade (LGPD, SOX), segregação de funções.
-- =============================================================================

-- =============================================================================
-- PARTE 1: ROLES (PAPÉIS / GRUPOS)
-- =============================================================================
-- Em vez de dar permissões para cada usuário individualmente,
-- cria-se ROLES (papéis) que agrupam permissões por função.

-- Cria role de engenheiro de dados (leitura e escrita em staging/raw)
CREATE ROLE engenheiro_dados NOLOGIN;  -- NOLOGIN = é um grupo, não um usuário

-- Cria role de analista (apenas leitura)
CREATE ROLE analista_dados NOLOGIN;

-- Cria role de administrador do pipeline
CREATE ROLE admin_pipeline NOLOGIN;

-- =============================================================================
-- PARTE 2: USUÁRIOS
-- =============================================================================

-- Cria usuário real (com login)
CREATE USER joao_silva WITH
    PASSWORD 'senha_forte_aqui_123!'
    CREATEDB              -- pode criar bancos
    NOSUPERUSER           -- não é superusuário
    VALID UNTIL '2025-12-31';  -- expira em 31/dez/2025

CREATE USER maria_santos WITH
    PASSWORD 'outra_senha_forte!'
    NOCREATEDB
    NOSUPERUSER;

CREATE USER pipeline_etl WITH
    PASSWORD 'senha_pipeline_etl!'
    NOCREATEDB
    NOSUPERUSER;

-- Atribui roles aos usuários
GRANT engenheiro_dados TO joao_silva;       -- João é engenheiro de dados
GRANT analista_dados   TO maria_santos;     -- Maria é analista
GRANT admin_pipeline   TO pipeline_etl;     -- Usuário de serviço do pipeline

-- =============================================================================
-- PARTE 3: GRANT — CONCEDER PERMISSÕES
-- =============================================================================

-- Permissões em BANCO DE DADOS
GRANT CONNECT ON DATABASE engenharia_dados TO engenheiro_dados;
GRANT CONNECT ON DATABASE engenharia_dados TO analista_dados;

-- Permissões em SCHEMA
GRANT USAGE ON SCHEMA public  TO engenheiro_dados;
GRANT USAGE ON SCHEMA public  TO analista_dados;
GRANT USAGE ON SCHEMA staging TO engenheiro_dados;
GRANT USAGE ON SCHEMA raw     TO engenheiro_dados;
GRANT USAGE ON SCHEMA dw      TO analista_dados;
GRANT USAGE ON SCHEMA dw      TO engenheiro_dados;

-- Permissões em TABELAS específicas
-- Analista: somente leitura
GRANT SELECT ON public.clientes   TO analista_dados;
GRANT SELECT ON public.pedidos    TO analista_dados;
GRANT SELECT ON public.produtos   TO analista_dados;

-- Engenheiro: leitura + escrita + atualização
GRANT SELECT, INSERT, UPDATE, DELETE ON public.clientes  TO engenheiro_dados;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.pedidos   TO engenheiro_dados;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.produtos  TO engenheiro_dados;

-- Permissão em TODAS as tabelas do schema de uma vez
GRANT SELECT ON ALL TABLES IN SCHEMA dw TO analista_dados;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA staging TO engenheiro_dados;

-- Permissão em SEQUENCES (necessário para INSERT com SERIAL)
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO engenheiro_dados;

-- Permissão em FUNÇÕES / PROCEDURES
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA util TO engenheiro_dados;

-- =============================================================================
-- PARTE 4: DEFAULT PRIVILEGES (permissões para objetos futuros)
-- =============================================================================
-- Garante que novos objetos criados já tenham as permissões corretas.
-- Sem isso, cada nova tabela precisaria de GRANT manual.

-- Toda nova tabela criada por joao_silva no schema staging
-- automaticamente concede SELECT para analista_dados
ALTER DEFAULT PRIVILEGES
    FOR ROLE joao_silva         -- quando este usuário criar
    IN SCHEMA staging           -- neste schema
    GRANT SELECT ON TABLES TO analista_dados;

-- Toda nova sequência criada por joao_silva no schema public
ALTER DEFAULT PRIVILEGES
    FOR ROLE joao_silva
    IN SCHEMA public
    GRANT USAGE, SELECT ON SEQUENCES TO engenheiro_dados;

-- =============================================================================
-- PARTE 5: REVOKE — REVOGAR PERMISSÕES
-- =============================================================================

-- Remove permissão de DELETE do engenheiro (só pode ler, inserir e atualizar)
REVOKE DELETE ON public.clientes FROM engenheiro_dados;

-- Remove permissão de um schema inteiro
REVOKE USAGE ON SCHEMA raw FROM analista_dados;

-- Remove role de um usuário
REVOKE analista_dados FROM maria_santos;

-- =============================================================================
-- PARTE 6: ROW LEVEL SECURITY — RLS (segurança em nível de linha)
-- =============================================================================
-- RLS permite que usuários vejam apenas as linhas às quais têm direito.
-- Essencial para: multi-tenant, dados regionais, LGPD.

-- Habilita RLS na tabela de clientes
ALTER TABLE public.clientes ENABLE ROW LEVEL SECURITY;

-- Policy: cada usuário só vê clientes da sua UF
-- (baseado em uma coluna de contexto ou função de sessão)
CREATE POLICY politica_uf_clientes
ON public.clientes
FOR SELECT
TO analista_dados
USING (
    uf = current_setting('app.uf_usuario', TRUE)  -- variável de sessão
);
-- Para definir: SET app.uf_usuario = 'SP'; (na conexão da aplicação)

-- Policy: pipeline_etl pode ver tudo (bypass RLS via BYPASSRLS role)
ALTER ROLE pipeline_etl BYPASSRLS;

-- Policy de superusuário (sempre pode ver tudo)
CREATE POLICY politica_admin
ON public.clientes
FOR ALL
TO admin_pipeline
USING (TRUE);   -- sem restrição

-- =============================================================================
-- PARTE 7: AUDITORIA DE PERMISSÕES
-- =============================================================================

-- Lista todas as permissões em tabelas do schema public
SELECT
    grantee                     AS beneficiario,
    table_name                  AS tabela,
    string_agg(privilege_type, ', ' ORDER BY privilege_type) AS permissoes
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND grantee NOT IN ('postgres', 'PUBLIC')
GROUP BY grantee, table_name
ORDER BY grantee, table_name;

-- Lista membros de cada role
SELECT
    r.rolname                   AS role,
    m.rolname                   AS membro
FROM pg_roles r
JOIN pg_auth_members am ON am.roleid = r.oid
JOIN pg_roles m         ON m.oid     = am.member
WHERE r.rolname IN ('engenheiro_dados','analista_dados','admin_pipeline')
ORDER BY r.rolname, m.rolname;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ ROLE vs USER (grupos vs usuários reais)
-- ✓ GRANT em banco, schema, tabela, sequência, função
-- ✓ GRANT em todas as tabelas de um schema de uma vez
-- ✓ DEFAULT PRIVILEGES (permissões automáticas para objetos futuros)
-- ✓ REVOKE (remoção de permissões)
-- ✓ Row Level Security (RLS) — controle por linha
-- ✓ Auditoria de permissões via information_schema
-- =============================================================================
-- Próximo módulo: 05-tcl — Transações
-- =============================================================================
