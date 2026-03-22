-- =============================================================================
-- MÓDULO 02 — MODELAGEM RELACIONAL
-- ARQUIVO: 01_normalizacao.sql
-- TEMA: Normalização — Formas Normais (1FN, 2FN, 3FN, BCNF)
-- =============================================================================
-- NORMALIZAÇÃO é o processo de organizar tabelas para:
--   → Eliminar redundância de dados
--   → Eliminar anomalias de inserção, atualização e exclusão
--   → Garantir integridade dos dados
--
-- Formas Normais (progressivas — cada uma inclui as anteriores):
--   0FN → 1FN → 2FN → 3FN → BCNF → 4FN → 5FN
--
-- Na prática, 3FN ou BCNF são suficientes para a maioria dos sistemas.
-- Data Warehouses frequentemente são DESNORMALIZADOS (Star Schema) para
-- melhor performance em consultas analíticas — ver módulo 07.
-- =============================================================================

-- =============================================================================
-- PARTE 1: EXEMPLO SEM NORMALIZAÇÃO (0FN — "tabela plana")
-- =============================================================================
-- Imagine uma planilha de pedidos exportada de um sistema legado.
-- Todos os dados em uma única tabela, sem separação lógica.

CREATE TABLE IF NOT EXISTS staging.pedidos_flat (
    pedido_id          INT,
    data_pedido        DATE,
    cliente_nome       VARCHAR(200),
    cliente_email      VARCHAR(254),
    cliente_cpf        CHAR(11),
    cliente_telefone   VARCHAR(20),
    cliente_cidade     VARCHAR(100),
    cliente_uf         CHAR(2),
    produto1_nome      VARCHAR(300),    -- PROBLEMA: colunas repetidas por número
    produto1_qtd       INT,
    produto1_preco     NUMERIC(12,2),
    produto2_nome      VARCHAR(300),    -- viola 1FN: grupos repetidos
    produto2_qtd       INT,
    produto2_preco     NUMERIC(12,2),
    produto3_nome      VARCHAR(300),
    produto3_qtd       INT,
    produto3_preco     NUMERIC(12,2),
    status             VARCHAR(50),
    vendedor_nome      VARCHAR(200),
    vendedor_email     VARCHAR(254),
    vendedor_regiao    VARCHAR(50)      -- departamento do vendedor embutido aqui!
);

-- PROBLEMAS DESTA ESTRUTURA:
-- 1. Grupos repetidos (produto1, produto2, produto3) → viola 1FN
-- 2. Redundância: cliente_nome aparece em todo pedido do mesmo cliente
-- 3. Anomalia de UPDATE: se o cliente mudar o email, precisa atualizar múltiplas linhas
-- 4. Anomalia de INSERT: não posso cadastrar um produto sem um pedido
-- 5. Anomalia de DELETE: excluir o único pedido de um cliente apaga o cliente
-- 6. Limite artificial: e se o pedido tiver 4 produtos? A tabela não comporta.

-- =============================================================================
-- PARTE 2: PRIMEIRA FORMA NORMAL (1FN)
-- =============================================================================
-- Regras da 1FN:
--   1. Cada coluna deve conter apenas valores atômicos (indivisíveis)
--   2. Cada coluna deve conter valores do mesmo tipo
--   3. Cada linha deve ser única (ter uma PK)
--   4. Sem grupos repetidos (sem colunas "produto1, produto2, produto3")

-- Transformação: separar grupos repetidos em linhas
-- Resultado 1FN: tabela de itens de pedido
CREATE TABLE IF NOT EXISTS staging.pedidos_1fn (
    pedido_id        INT,
    data_pedido      DATE,
    cliente_nome     VARCHAR(200),      -- ainda redundante (mesma info por pedido do cliente)
    cliente_email    VARCHAR(254),
    cliente_cpf      CHAR(11),
    cliente_cidade   VARCHAR(100),
    cliente_uf       CHAR(2),
    produto_nome     VARCHAR(300),      -- agora: uma linha por produto (sem grupos repetidos)
    produto_qtd      INT,
    produto_preco    NUMERIC(12,2),
    status           VARCHAR(50),
    PRIMARY KEY (pedido_id, produto_nome)   -- PK composta para garantir unicidade
);

-- AINDA HÁ PROBLEMAS:
-- 1. Dados do cliente se repetem em todo pedido (redundância)
-- 2. Dados do produto se repetem se o produto aparecer em múltiplos pedidos

-- =============================================================================
-- PARTE 3: SEGUNDA FORMA NORMAL (2FN)
-- =============================================================================
-- Pré-requisito: estar em 1FN
-- Regra da 2FN:
--   Toda coluna não-chave deve depender da CHAVE PRIMÁRIA COMPLETA.
--   (Elimina dependências parciais — quando uma coluna depende apenas de PARTE da PK composta)
-- Observação: 2FN só é relevante quando a PK é COMPOSTA.

-- Na tabela 1FN (pedidos_1fn):
-- PK = (pedido_id, produto_nome)
-- cliente_nome depende APENAS de pedido_id (dependência parcial!) → viola 2FN
-- produto_preco depende APENAS de produto_nome (dependência parcial!) → viola 2FN

-- Solução: separar em tabelas distintas

-- Tabela de pedidos (depende de pedido_id)
CREATE TABLE IF NOT EXISTS staging.pedidos_2fn (
    pedido_id        INT  PRIMARY KEY,
    data_pedido      DATE NOT NULL,
    cliente_nome     VARCHAR(200),      -- depende SOMENTE de pedido_id ✓
    cliente_email    VARCHAR(254),      -- ainda redundante entre pedidos do mesmo cliente
    cliente_cpf      CHAR(11),
    cliente_cidade   VARCHAR(100),
    status           VARCHAR(50)
);

-- Tabela de produtos (depende de produto_nome/id)
CREATE TABLE IF NOT EXISTS staging.produtos_2fn (
    produto_nome     VARCHAR(300) PRIMARY KEY,
    produto_preco    NUMERIC(12,2)    -- depende SOMENTE de produto_nome ✓
);

-- Tabela de itens (depende da chave composta completa)
CREATE TABLE IF NOT EXISTS staging.itens_2fn (
    pedido_id        INT  REFERENCES staging.pedidos_2fn(pedido_id),
    produto_nome     VARCHAR(300) REFERENCES staging.produtos_2fn(produto_nome),
    produto_qtd      INT NOT NULL,     -- depende de (pedido_id + produto_nome) ✓
    PRIMARY KEY (pedido_id, produto_nome)
);

-- AINDA HÁ PROBLEMA:
-- cliente_email, cliente_cpf, cliente_cidade dependem de cliente_nome
-- (não do pedido_id diretamente) → viola 3FN

-- =============================================================================
-- PARTE 4: TERCEIRA FORMA NORMAL (3FN)
-- =============================================================================
-- Pré-requisito: estar em 2FN
-- Regra da 3FN:
--   Toda coluna não-chave deve depender DIRETAMENTE da chave primária.
--   (Elimina dependências transitivas — coluna B depende de coluna A que depende da PK)

-- Dependência transitiva identificada:
-- pedido_id → cliente_nome → cliente_email (transitiva!) → viola 3FN
-- pedido_id → cliente_nome → cliente_cpf   (transitiva!) → viola 3FN

-- Solução: extrair a entidade "cliente" para sua própria tabela

-- Tabela de clientes (entidade própria)
CREATE TABLE IF NOT EXISTS staging.clientes_3fn (
    cliente_id       SERIAL       PRIMARY KEY,
    cliente_nome     VARCHAR(200) NOT NULL,
    cliente_email    VARCHAR(254) UNIQUE,  -- depende de cliente_id ✓
    cliente_cpf      CHAR(11)     UNIQUE,  -- depende de cliente_id ✓
    cliente_cidade   VARCHAR(100),
    cliente_uf       CHAR(2)
);

-- Tabela de pedidos (referencia cliente por FK)
CREATE TABLE IF NOT EXISTS staging.pedidos_3fn (
    pedido_id        SERIAL       PRIMARY KEY,
    data_pedido      DATE         NOT NULL,
    cliente_id       INT          NOT NULL REFERENCES staging.clientes_3fn(cliente_id),
                                           -- FK para clientes (sem redundância) ✓
    status           VARCHAR(50)
);

-- Resultado final em 3FN:
-- ✓ Sem redundância de dados de clientes
-- ✓ Para atualizar email do cliente: 1 update em 1 linha
-- ✓ Pode inserir cliente sem precisar de pedido
-- ✓ Excluir pedido não exclui o cliente

-- =============================================================================
-- PARTE 5: BCNF — BOYCE-CODD NORMAL FORM (3.5FN)
-- =============================================================================
-- Versão mais rigorosa da 3FN.
-- Regra: para toda dependência funcional X → Y, X deve ser uma superchave.
-- Na prática: BCNF é violada quando há dependências funcionais entre
-- colunas não-chave em situações com chaves candidatas sobrepostas.
-- Exemplo clássico: tabela de ensalamento com (aluno, disciplina, professor)
-- onde professor → disciplina (professor dá APENAS 1 disciplina).

CREATE TABLE IF NOT EXISTS staging.ensalamento_3fn (
    aluno_id      INT,
    professor_id  INT,
    disciplina    VARCHAR(100),
    -- professor_id → disciplina (viola BCNF: professor_id não é superchave aqui)
    PRIMARY KEY (aluno_id, disciplina)
);

-- Solução BCNF: separar a dependência professor → disciplina
CREATE TABLE IF NOT EXISTS staging.professor_disciplina (
    professor_id  INT          PRIMARY KEY,
    disciplina    VARCHAR(100) NOT NULL
);

CREATE TABLE IF NOT EXISTS staging.matriculas_bcnf (
    aluno_id      INT,
    professor_id  INT REFERENCES staging.professor_disciplina(professor_id),
    PRIMARY KEY (aluno_id, professor_id)
);

-- =============================================================================
-- PARTE 6: QUANDO DESNORMALIZAR?
-- =============================================================================
/*
Normalização é ideal para:
  → Sistemas OLTP (transacionais): e-commerce, ERP, CRM
  → Quando os dados são frequentemente INSERIDOS e ATUALIZADOS
  → Quando a consistência é crítica

Desnormalização é preferível em:
  → Data Warehouse e Data Marts (OLAP)
  → Dashboards e relatórios (muitas leituras, poucas escritas)
  → Quando a performance de leitura é mais importante que espaço/consistência
  → Big Data (columnar storage como Parquet, ORC)

Estratégias de desnormalização:
  → Star Schema (tabela fato + dimensões planas) — ver módulo 07
  → Snowflake Schema (dimensões normalizadas)
  → Colunas duplicadas estratégicas (para evitar JOINs caros)
  → Pré-agregação (tabelas de resumo/materialized views)
*/

-- Exemplo: tabela desnormalizada para relatório (evita 3 JOINs)
CREATE TABLE IF NOT EXISTS dw.pedidos_desnormalizado AS
SELECT
    p.pedido_id,
    p.data_pedido,
    c.nome           AS cliente_nome,
    c.email          AS cliente_email,
    c.uf             AS cliente_uf,
    sp.codigo        AS status,
    p.valor_total,
    cat.nome         AS categoria_produto,
    prod.nome        AS produto_nome,
    ip.quantidade,
    ip.preco_unitario
FROM       public.pedidos       p
INNER JOIN public.clientes      c   ON c.cliente_id   = p.cliente_id
INNER JOIN public.status_pedido sp  ON sp.status_id   = p.status_id
INNER JOIN public.itens_pedido  ip  ON ip.pedido_id   = p.pedido_id
INNER JOIN public.produtos      prod ON prod.produto_id = ip.produto_id
INNER JOIN public.categorias    cat  ON cat.categoria_id = prod.categoria_id;
-- Esta tabela é "wide" (larga): contém redundância intencional.
-- Consultas analíticas não precisam de JOINs: mais rápido.

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ 0FN: tabela plana sem estrutura — problemas e anomalias
-- ✓ 1FN: valores atômicos, sem grupos repetidos, PK definida
-- ✓ 2FN: sem dependências parciais (chaves compostas)
-- ✓ 3FN: sem dependências transitivas
-- ✓ BCNF: toda dependência funcional deve ter superchave como determinante
-- ✓ Quando normalizar vs. desnormalizar (OLTP vs. OLAP)
-- =============================================================================
-- Próximo arquivo: 02_modelo_dimensional.sql
-- =============================================================================
