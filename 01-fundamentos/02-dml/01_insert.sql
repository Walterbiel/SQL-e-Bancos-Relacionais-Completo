-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 01_insert.sql
-- TEMA: DML — Data Manipulation Language
-- TÓPICO: INSERT — inserção de dados
-- =============================================================================
-- DML são os comandos que MANIPULAM dados dentro das tabelas.
-- Comandos DML: INSERT, UPDATE, DELETE, MERGE (UPSERT)
-- DML pode ser revertido com ROLLBACK (ao contrário do DDL).
-- =============================================================================

-- =============================================================================
-- PARTE 1: INSERT SIMPLES (uma linha)
-- =============================================================================

-- Sintaxe com lista explícita de colunas (SEMPRE prefira esta forma):
-- → Deixa claro quais colunas estão sendo preenchidas
-- → Resistente a mudanças na ordem das colunas
-- → Colunas não listadas recebem seu DEFAULT ou NULL

INSERT INTO public.fornecedores (razao_social, nome_fantasia, cnpj, email, uf, cidade)
VALUES (
    'Tech Distribuidora Ltda',   -- razao_social
    'TechDist',                  -- nome_fantasia
    '12345678000195',            -- cnpj (14 dígitos sem pontuação)
    'contato@techdist.com.br',   -- email
    'SP',                        -- uf
    'São Paulo'                  -- cidade
);
-- O campo 'ativo' recebe TRUE (DEFAULT) e 'criado_em' recebe NOW() (DEFAULT)

-- Sintaxe SEM lista de colunas (EVITE — frágil e perigoso):
-- Exige que os valores estejam na MESMA ORDEM das colunas da tabela.
-- Qualquer ALTER TABLE (ADD COLUMN) pode quebrar este insert.
-- INSERT INTO public.fornecedores VALUES (DEFAULT, 'Outro Forn', NULL, ...);

-- =============================================================================
-- PARTE 2: INSERT MÚLTIPLO (várias linhas de uma vez)
-- =============================================================================
-- Muito mais eficiente que múltiplos INSERTs individuais.
-- Reduz round-trips ao banco e overhead de transação.

INSERT INTO public.fornecedores (razao_social, nome_fantasia, cnpj, uf, cidade)
VALUES
    ('Eletro Atacado SA',     'EletroAT',   '98765432000188', 'MG', 'Belo Horizonte'),
    ('Moda Brasil Eireli',    'ModaBR',     '11223344000177', 'SP', 'Campinas'),
    ('Livros do Norte LTDA',  'LivrosN',    '55667788000166', 'AM', 'Manaus'),
    ('Alimentos Sul SA',      'AlimSul',    '99887766000155', 'RS', 'Porto Alegre'),
    ('Casa & Arte Eireli',    'CasaArte',   '44332211000144', 'RJ', 'Rio de Janeiro');
-- Todas as 5 linhas são inseridas em UMA única operação

-- =============================================================================
-- PARTE 3: INSERT COM RETURNING (retorna dados inseridos)
-- =============================================================================
-- RETURNING é uma extensão do PostgreSQL (não existe no MySQL padrão).
-- Muito útil para capturar o ID gerado pelo SERIAL/SEQUENCE,
-- ou para confirmar os valores que foram inseridos.

INSERT INTO public.categorias (nome, descricao)
VALUES ('Games', 'Jogos digitais, consoles e acessórios gamer')
RETURNING
    categoria_id,       -- retorna o ID auto-gerado
    nome,
    criado_em;          -- retorna o timestamp gerado pelo DEFAULT NOW()

-- Uso comum em aplicações: capturar o ID para usar em inserts relacionados
-- Em PL/pgSQL: INSERT INTO ... RETURNING id INTO v_id;

-- =============================================================================
-- PARTE 4: INSERT ... ON CONFLICT (UPSERT)
-- =============================================================================
-- UPSERT = UPDATE or INSERT
-- Se o registro existir (conflito de PK ou UNIQUE), atualiza. Se não, insere.
-- Essencial em pipelines ETL para reprocessamento idempotente.

-- Exemplo: inserir cliente, se já existir o email, atualiza telefone e nome
INSERT INTO public.clientes (nome, email, telefone, uf, cidade)
VALUES ('Maria Silva', 'maria@email.com', '11999991111', 'SP', 'São Paulo')
ON CONFLICT (email)           -- coluna que pode conflitar (deve ter UNIQUE ou PK)
DO UPDATE SET
    nome          = EXCLUDED.nome,       -- EXCLUDED = valores que tentamos inserir
    telefone      = EXCLUDED.telefone,
    atualizado_em = NOW()
-- WHERE: só atualiza se algum campo realmente mudou (evita write amplification)
WHERE
    public.clientes.nome      IS DISTINCT FROM EXCLUDED.nome
    OR public.clientes.telefone IS DISTINCT FROM EXCLUDED.telefone;

-- Alternativa: ON CONFLICT DO NOTHING (ignora o erro, não faz nada)
INSERT INTO public.status_pedido (codigo, descricao, ordem)
VALUES ('AGUARDANDO_PAGAMENTO', 'Aguardando pagamento', 1)
ON CONFLICT (codigo) DO NOTHING;   -- se já existir o código, não faz nada

-- =============================================================================
-- PARTE 5: INSERT ... SELECT (copiar dados de outra tabela)
-- =============================================================================
-- Insere dados resultantes de uma query SELECT.
-- Extremamente usado em ETL: copiar, transformar e carregar dados entre tabelas.

-- Exemplo: cria tabela de histórico e copia clientes inativos
CREATE TABLE IF NOT EXISTS public.clientes_historico (
    LIKE public.clientes INCLUDING ALL   -- copia estrutura completa (colunas + constraints + índices)
);
-- LIKE ... INCLUDING ALL: copia colunas, defaults, constraints e índices

-- Copia clientes inativos para a tabela de histórico
INSERT INTO public.clientes_historico
SELECT *
FROM   public.clientes
WHERE  ativo = FALSE
  AND  atualizado_em < NOW() - INTERVAL '1 year';  -- inativos há mais de 1 ano

-- =============================================================================
-- PARTE 6: INSERT COM DADOS DE MÚLTIPLAS TABELAS (INSERT ... SELECT com JOIN)
-- =============================================================================

-- Cria tabela de resumo de clientes por região
CREATE TABLE IF NOT EXISTS public.resumo_clientes_regiao (
    regiao_id      INT         NOT NULL,
    regiao_nome    VARCHAR(50) NOT NULL,
    total_clientes INT         NOT NULL DEFAULT 0,
    gerado_em      TIMESTAMP   NOT NULL DEFAULT NOW()
);

-- Carrega o resumo combinando dados de duas tabelas
INSERT INTO public.resumo_clientes_regiao (regiao_id, regiao_nome, total_clientes)
SELECT
    r.regiao_id,
    r.nome           AS regiao_nome,
    COUNT(c.cliente_id) AS total_clientes
FROM       public.regioes  r
LEFT JOIN  public.clientes c ON c.regiao_id = r.regiao_id AND c.ativo = TRUE
GROUP BY   r.regiao_id, r.nome
ORDER BY   r.regiao_id;

-- =============================================================================
-- PARTE 7: INSERT COM CTE (WITH ... INSERT)
-- =============================================================================
-- CTEs tornam inserts complexos mais legíveis e organizados.

-- Insere um pedido completo (cabeçalho + itens) usando CTEs
WITH
-- Passo 1: pega o status inicial do pedido
status_inicial AS (
    SELECT status_id
    FROM   public.status_pedido
    WHERE  codigo = 'AGUARDANDO_PAGAMENTO'
),
-- Passo 2: insere o pedido e retorna o ID gerado
pedido_inserido AS (
    INSERT INTO public.pedidos (cliente_id, status_id, valor_subtotal, canal_venda)
    SELECT
        1,           -- cliente_id (exemplo)
        status_id,   -- status do CTE anterior
        250.00,
        'app'
    FROM status_inicial
    RETURNING pedido_id
)
-- Passo 3: insere os itens usando o pedido_id gerado
INSERT INTO public.itens_pedido (pedido_id, produto_id, quantidade, preco_unitario)
SELECT
    pi.pedido_id,
    1,        -- produto_id (exemplo)
    2,        -- quantidade
    125.00    -- preco_unitario
FROM pedido_inserido pi;

-- =============================================================================
-- PARTE 8: CARGA MASSIVA — BOAS PRÁTICAS PARA ETL
-- =============================================================================
-- Para grandes volumes de dados, use estratégias de otimização:

-- 1. DESABILITAR TRIGGERS temporariamente (se seguro)
ALTER TABLE public.itens_pedido DISABLE TRIGGER ALL;
-- ... inserções em massa ...
ALTER TABLE public.itens_pedido ENABLE TRIGGER ALL;

-- 2. DESABILITAR ÍNDICES (recriar depois é mais rápido que manter durante inserção)
-- Em PostgreSQL não há sintaxe direta; use tabelas sem índices e crie depois.

-- 3. Inserir em LOTES (batches) — ex: 1000 linhas por transação
-- BEGIN;
-- INSERT INTO tabela ... (1000 linhas);
-- COMMIT;
-- BEGIN;
-- INSERT INTO tabela ... (próximas 1000);
-- COMMIT;

-- 4. COPY (PostgreSQL) — método mais rápido para carga de arquivos CSV
-- \COPY public.clientes (nome, email, cpf, uf, cidade)
-- FROM '/caminho/arquivo.csv'
-- WITH (FORMAT CSV, HEADER TRUE, DELIMITER ',', ENCODING 'UTF8');

-- =============================================================================
-- VERIFICAÇÃO DOS DADOS INSERIDOS
-- =============================================================================

SELECT COUNT(*) AS total_fornecedores FROM public.fornecedores;
SELECT COUNT(*) AS total_categorias   FROM public.categorias;

SELECT * FROM public.fornecedores ORDER BY criado_em DESC LIMIT 10;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ INSERT simples com lista explícita de colunas
-- ✓ INSERT múltiplo (batch insert)
-- ✓ RETURNING para capturar valores gerados
-- ✓ ON CONFLICT DO UPDATE (UPSERT) — fundamental em ETL idempotente
-- ✓ ON CONFLICT DO NOTHING
-- ✓ INSERT ... SELECT (copiar entre tabelas)
-- ✓ INSERT ... SELECT com JOIN
-- ✓ INSERT com CTE (transações complexas organizadas)
-- ✓ Boas práticas de carga massiva (COPY, lotes, disable triggers)
-- =============================================================================
-- Próximo arquivo: 02_update.sql
-- =============================================================================
