-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 01_select_basico.sql
-- TEMA: DQL — Data Query Language
-- TÓPICO: SELECT — fundamentos e todas as cláusulas
-- =============================================================================
-- DQL = Data Query Language: linguagem de consulta de dados.
-- O SELECT é o comando mais usado em SQL.
-- Ordem de ESCRITA (sintaxe):
--   SELECT → FROM → JOIN → WHERE → GROUP BY → HAVING → ORDER BY → LIMIT
-- Ordem de EXECUÇÃO (motor SQL processa nesta ordem):
--   FROM → JOIN → WHERE → GROUP BY → HAVING → SELECT → ORDER BY → LIMIT
-- Entender a ordem de execução é essencial para evitar erros e otimizar queries.
-- =============================================================================

-- =============================================================================
-- PARTE 1: SELECT BÁSICO
-- =============================================================================

-- Seleciona TODAS as colunas (evite em produção — traz colunas desnecessárias)
SELECT * FROM public.clientes LIMIT 5;

-- Seleciona colunas específicas (prefira sempre)
SELECT
    cliente_id,
    nome,
    email,
    uf
FROM public.clientes
LIMIT 10;

-- Alias de coluna (AS — renomeia na saída)
SELECT
    cliente_id                      AS id,
    nome                            AS nome_completo,
    email                           AS endereco_email,
    UPPER(uf)                       AS estado,          -- função + alias
    DATE_PART('year', AGE(data_nascimento)) AS idade    -- expressão complexa
FROM public.clientes
LIMIT 10;

-- =============================================================================
-- PARTE 2: EXPRESSÕES E FUNÇÕES NO SELECT
-- =============================================================================

-- Funções de texto
SELECT
    nome,
    UPPER(nome)                     AS nome_maiusculo,
    LOWER(nome)                     AS nome_minusculo,
    LENGTH(nome)                    AS tamanho_nome,
    TRIM(nome)                      AS sem_espacos,
    LEFT(nome, 10)                  AS primeiros_10,
    RIGHT(nome, 5)                  AS ultimos_5,
    SUBSTRING(nome FROM 1 FOR 5)    AS primeiros_5_chars,
    REPLACE(nome, 'a', '@')         AS substituicao,
    POSITION('Silva' IN nome)       AS posicao_silva  -- 0 se não encontrar
FROM public.clientes
LIMIT 10;

-- Funções numéricas
SELECT
    produto_id,
    preco_venda,
    ROUND(preco_venda, 0)           AS preco_arredondado,
    CEIL(preco_venda)               AS preco_teto,
    FLOOR(preco_venda)              AS preco_piso,
    ABS(preco_venda - preco_custo)  AS diferenca_absoluta,
    POWER(preco_venda, 2)           AS preco_ao_quadrado,
    SQRT(preco_venda)               AS raiz_quadrada,
    MOD(produto_id, 2)              AS par_ou_impar     -- 0=par, 1=impar
FROM public.produtos
LIMIT 10;

-- Funções de data/hora
SELECT
    pedido_id,
    data_pedido,
    DATE(data_pedido)               AS somente_data,
    DATE_PART('year',  data_pedido) AS ano,
    DATE_PART('month', data_pedido) AS mes,
    DATE_PART('day',   data_pedido) AS dia,
    DATE_PART('hour',  data_pedido) AS hora,
    TO_CHAR(data_pedido, 'DD/MM/YYYY HH24:MI') AS data_formatada,
    NOW() - data_pedido             AS tempo_decorrido,
    data_pedido + INTERVAL '30 days' AS prazo_devolucao,
    EXTRACT(DOW FROM data_pedido)   AS dia_semana  -- 0=domingo, 6=sábado
FROM public.pedidos
LIMIT 10;

-- =============================================================================
-- PARTE 3: CLÁUSULA WHERE (filtros)
-- =============================================================================

-- Operadores de comparação
SELECT * FROM public.produtos WHERE preco_venda > 100.00;
SELECT * FROM public.produtos WHERE preco_venda >= 100.00 AND preco_venda <= 500.00;
SELECT * FROM public.produtos WHERE estoque_atual = 0;
SELECT * FROM public.produtos WHERE estoque_atual <> 0;  -- diferente (também: !=)

-- BETWEEN (inclusive nos dois extremos)
SELECT * FROM public.produtos
WHERE preco_venda BETWEEN 50.00 AND 200.00;  -- equivale a >= 50 AND <= 200

-- IN (lista de valores)
SELECT * FROM public.clientes
WHERE uf IN ('SP', 'RJ', 'MG', 'ES');  -- mais limpo que múltiplos OR

-- NOT IN (cuidado com NULL: NOT IN retorna FALSO se algum valor da lista for NULL)
SELECT * FROM public.clientes
WHERE uf NOT IN ('SP', 'RJ');

-- LIKE (correspondência de padrão)
-- % = qualquer sequência de caracteres
-- _ = exatamente um caractere
SELECT * FROM public.clientes WHERE nome LIKE 'Maria%';     -- começa com Maria
SELECT * FROM public.clientes WHERE nome LIKE '%Silva';     -- termina com Silva
SELECT * FROM public.clientes WHERE nome LIKE '%da%';      -- contém "da"
SELECT * FROM public.clientes WHERE email LIKE '___@%';    -- email com 3 chars antes do @

-- ILIKE (case-insensitive — PostgreSQL)
SELECT * FROM public.clientes WHERE nome ILIKE '%maria%';  -- ignora maiúsculas/minúsculas

-- IS NULL / IS NOT NULL (NUNCA use = NULL ou != NULL)
SELECT * FROM public.funcionarios WHERE data_demissao IS NULL;     -- ainda empregados
SELECT * FROM public.funcionarios WHERE data_demissao IS NOT NULL; -- demitidos

-- Combinação com AND / OR / NOT
SELECT *
FROM public.produtos
WHERE (categoria_id = 1 OR categoria_id = 2)
  AND preco_venda > 100.00
  AND ativo = TRUE
  AND estoque_atual > 0;

-- =============================================================================
-- PARTE 4: ORDER BY (ordenação)
-- =============================================================================

-- Ordem crescente (ASC — padrão)
SELECT nome, preco_venda FROM public.produtos ORDER BY preco_venda ASC;

-- Ordem decrescente (DESC)
SELECT nome, preco_venda FROM public.produtos ORDER BY preco_venda DESC;

-- Múltiplos critérios de ordenação
SELECT nome, uf, cidade FROM public.clientes
ORDER BY uf ASC, cidade ASC, nome ASC;  -- estado → cidade → nome

-- Ordenar por expressão / função
SELECT nome, data_nascimento FROM public.clientes
ORDER BY DATE_PART('month', data_nascimento), DATE_PART('day', data_nascimento);
-- Útil para listar aniversários cronologicamente

-- NULLS FIRST / NULLS LAST (onde colocar os NULLs)
SELECT nome, data_demissao FROM public.funcionarios
ORDER BY data_demissao NULLS LAST;  -- NULL vai para o final

-- Ordenar por número de coluna (evite — frágil)
SELECT nome, email, uf FROM public.clientes ORDER BY 3;  -- ordena por uf (3ª coluna)

-- =============================================================================
-- PARTE 5: LIMIT e OFFSET (paginação)
-- =============================================================================

-- LIMIT: máximo de linhas retornadas
SELECT * FROM public.produtos ORDER BY preco_venda DESC LIMIT 10;  -- top 10 mais caros

-- OFFSET: pula as primeiras N linhas
SELECT * FROM public.produtos ORDER BY produto_id LIMIT 10 OFFSET 20;  -- página 3 (10 por página)

-- Padrão de paginação: página P, tamanho T
-- LIMIT T OFFSET (P - 1) * T
-- Página 1: LIMIT 10 OFFSET 0
-- Página 2: LIMIT 10 OFFSET 10
-- Página 3: LIMIT 10 OFFSET 20

-- =============================================================================
-- PARTE 6: DISTINCT (remove duplicatas)
-- =============================================================================

-- Retorna valores únicos de uma coluna
SELECT DISTINCT uf FROM public.clientes ORDER BY uf;

-- DISTINCT em múltiplas colunas (combinação única)
SELECT DISTINCT uf, cidade FROM public.clientes ORDER BY uf, cidade;

-- COUNT DISTINCT (conta valores distintos)
SELECT COUNT(DISTINCT uf) AS estados_com_clientes FROM public.clientes;

-- =============================================================================
-- PARTE 7: CASE WHEN (lógica condicional no SELECT)
-- =============================================================================

-- CASE simples (compara valor exato)
SELECT
    produto_id,
    nome,
    categoria_id,
    CASE categoria_id
        WHEN 1 THEN 'Eletrônicos'
        WHEN 2 THEN 'Informática'
        WHEN 3 THEN 'Casa e Jardim'
        ELSE        'Outros'
    END AS categoria_nome

FROM public.produtos LIMIT 10;

-- CASE buscado (condição completa — mais flexível)
SELECT
    produto_id,
    nome,
    preco_venda,
    estoque_atual,
    CASE
        WHEN estoque_atual = 0                   THEN 'Sem estoque'
        WHEN estoque_atual < estoque_minimo      THEN 'Estoque crítico'
        WHEN estoque_atual < estoque_minimo * 2  THEN 'Estoque baixo'
        ELSE                                          'Estoque OK'
    END AS situacao_estoque,
    CASE
        WHEN preco_venda < 50    THEN 'Baixo'
        WHEN preco_venda < 500   THEN 'Médio'
        WHEN preco_venda < 2000  THEN 'Alto'
        ELSE                          'Premium'
    END AS faixa_preco
FROM public.produtos
WHERE ativo = TRUE
ORDER BY preco_venda;

-- CASE com ELSE NULL (quando não há valor padrão)
SELECT
    nome,
    CASE WHEN genero = 'M' THEN 'Masculino'
         WHEN genero = 'F' THEN 'Feminino'
         WHEN genero = 'O' THEN 'Outro'
         WHEN genero = 'N' THEN 'Não informado'
         ELSE NULL    -- explícito, mas é o comportamento padrão sem ELSE
    END AS genero_descricao
FROM public.clientes;

-- =============================================================================
-- PARTE 8: COALESCE e NULLIF
-- =============================================================================

-- COALESCE: retorna o primeiro valor NÃO NULO da lista
SELECT
    nome,
    COALESCE(telefone, email, 'sem contato') AS melhor_contato,
    COALESCE(cidade, 'Cidade não informada')  AS cidade_display
FROM public.clientes;

-- NULLIF: retorna NULL se os dois valores são iguais, caso contrário retorna o primeiro
-- Útil para evitar divisão por zero
SELECT
    produto_id,
    preco_venda,
    preco_custo,
    -- Sem NULLIF: se preco_custo = 0, causa divisão por zero!
    (preco_venda - preco_custo) / NULLIF(preco_custo, 0) AS margem_percentual
FROM public.produtos;

-- =============================================================================
-- PARTE 9: SUBQUERY NO SELECT (escalar)
-- =============================================================================

-- Subquery escalar: retorna UM único valor por linha
SELECT
    p.produto_id,
    p.nome,
    p.preco_venda,
    -- Subquery escalar: média de preços da mesma categoria
    (SELECT AVG(p2.preco_venda)
     FROM   public.produtos p2
     WHERE  p2.categoria_id = p.categoria_id
       AND  p2.ativo = TRUE) AS media_preco_categoria,
    -- Diferença em relação à média
    p.preco_venda - (
        SELECT AVG(p2.preco_venda)
        FROM   public.produtos p2
        WHERE  p2.categoria_id = p.categoria_id
    ) AS diferenca_da_media
FROM public.produtos p
WHERE p.ativo = TRUE
ORDER BY p.categoria_id, p.preco_venda;
-- NOTA: subqueries escalares no SELECT são convenientes mas podem ser lentas
-- para grandes volumes. Prefira JOINs ou CTEs nesse caso.

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ SELECT básico e colunas específicas
-- ✓ Alias de coluna (AS)
-- ✓ Funções de texto, numéricas e de data
-- ✓ WHERE com todos os operadores: =, <>, BETWEEN, IN, LIKE, IS NULL
-- ✓ AND / OR / NOT
-- ✓ ORDER BY (ASC, DESC, NULLS LAST)
-- ✓ LIMIT e OFFSET (paginação)
-- ✓ DISTINCT e COUNT DISTINCT
-- ✓ CASE WHEN simples e buscado
-- ✓ COALESCE e NULLIF
-- ✓ Subquery escalar no SELECT
-- =============================================================================
-- Próximo arquivo: 02_filtros_where.sql
-- =============================================================================
