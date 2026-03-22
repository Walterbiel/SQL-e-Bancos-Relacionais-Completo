-- =============================================================================
-- MÓDULO 01 — FUNDAMENTOS SQL
-- ARQUIVO: 03_joins.sql
-- TEMA: DQL — JOINs: combinando dados de múltiplas tabelas
-- =============================================================================
-- JOIN é o coração do SQL relacional.
-- Permite combinar dados de duas ou mais tabelas com base em uma condição.
-- Tipos: INNER JOIN, LEFT JOIN, RIGHT JOIN, FULL OUTER JOIN, CROSS JOIN, SELF JOIN
-- =============================================================================

-- =============================================================================
-- PARTE 1: INNER JOIN — apenas registros com correspondência nos dois lados
-- =============================================================================
-- Retorna apenas as linhas que têm correspondência em AMBAS as tabelas.
-- Linhas sem par são descartadas.
-- É o JOIN mais comum e o mais eficiente na maioria dos casos.

-- Sintaxe moderna (INNER JOIN ... ON):
SELECT
    p.pedido_id,
    p.data_pedido,
    c.nome          AS cliente,
    c.email,
    sp.codigo       AS status
FROM       public.pedidos       p
INNER JOIN public.clientes      c  ON c.cliente_id = p.cliente_id
INNER JOIN public.status_pedido sp ON sp.status_id = p.status_id
ORDER BY   p.data_pedido DESC
LIMIT 20;

-- INNER JOIN implícito (sintaxe antiga — evite, menos legível):
-- SELECT * FROM pedidos p, clientes c WHERE p.cliente_id = c.cliente_id;

-- =============================================================================
-- PARTE 2: LEFT JOIN — todos da esquerda, correspondência ou NULL da direita
-- =============================================================================
-- Retorna TODAS as linhas da tabela da esquerda (FROM).
-- Linhas sem par na direita recebem NULL nas colunas da tabela da direita.
-- Mais usado para "encontrar registros sem par" ou "preservar todos os registros".

-- Todos os clientes, com ou sem pedidos
SELECT
    c.cliente_id,
    c.nome,
    COUNT(p.pedido_id)          AS qtd_pedidos,     -- 0 para clientes sem pedidos
    COALESCE(SUM(p.valor_total), 0) AS total_gasto   -- 0 para sem pedidos
FROM       public.clientes c
LEFT JOIN  public.pedidos  p ON p.cliente_id = c.cliente_id
WHERE      c.ativo = TRUE
GROUP BY   c.cliente_id, c.nome
ORDER BY   qtd_pedidos DESC;

-- Padrão anti-join com LEFT JOIN: clientes SEM pedido algum
SELECT
    c.cliente_id,
    c.nome,
    c.email,
    c.criado_em
FROM       public.clientes c
LEFT JOIN  public.pedidos  p ON p.cliente_id = c.cliente_id
WHERE      p.pedido_id IS NULL   -- a linha da direita é NULL = sem correspondência
ORDER BY   c.criado_em DESC;

-- =============================================================================
-- PARTE 3: RIGHT JOIN — todos da direita, correspondência ou NULL da esquerda
-- =============================================================================
-- Espelho do LEFT JOIN. Retorna TODAS as linhas da tabela da direita.
-- Raramente necessário — geralmente reescreve-se como LEFT JOIN invertendo as tabelas.

-- Produtos sem vendas (que nunca foram pedidos)
SELECT
    prod.produto_id,
    prod.nome,
    prod.preco_venda,
    ip.pedido_id        -- NULL se nunca foi pedido
FROM       public.itens_pedido ip
RIGHT JOIN public.produtos     prod ON prod.produto_id = ip.produto_id
WHERE      ip.pedido_id IS NULL
  AND      prod.ativo = TRUE
ORDER BY   prod.criado_em DESC;

-- =============================================================================
-- PARTE 4: FULL OUTER JOIN — todos os registros de ambos os lados
-- =============================================================================
-- Retorna TODAS as linhas de ambas as tabelas.
-- Linhas sem correspondência recebem NULL nos campos da tabela oposta.
-- Útil para comparar duas tabelas e encontrar diferenças.

-- Comparação entre tabela de produtos e tabela de preços (detectar desincronias)
SELECT
    COALESCE(p.produto_id, pp.produto_id) AS produto_id,
    p.nome                                 AS nome_produto,
    p.preco_venda                          AS preco_na_tabela_produtos,
    pp.preco_venda                         AS preco_na_tabela_precos,
    CASE
        WHEN p.produto_id  IS NULL THEN 'Só na tabela de preços (órfão)'
        WHEN pp.produto_id IS NULL THEN 'Só na tabela de produtos (sem preço)'
        WHEN p.preco_venda <> pp.preco_venda THEN 'Preços divergentes!'
        ELSE                                      'OK'
    END AS situacao
FROM       public.produtos       p
FULL JOIN  public.produtos_preco pp ON pp.produto_id = p.produto_id
WHERE      p.produto_id IS NULL OR pp.produto_id IS NULL
        OR p.preco_venda <> pp.preco_venda
ORDER BY   situacao, produto_id;

-- =============================================================================
-- PARTE 5: CROSS JOIN — produto cartesiano
-- =============================================================================
-- Combina CADA linha da esquerda com CADA linha da direita.
-- N linhas × M linhas = N×M combinações.
-- Cuidado: pode gerar volumes explosivos de dados.
-- Útil para: gerar combinações, criar tabelas de datas, criar calendários.

-- Exemplo controlado: combinações de categoria e fornecedor
SELECT
    cat.nome  AS categoria,
    forn.nome_fantasia AS fornecedor
FROM public.categorias  cat
CROSS JOIN public.fornecedores forn
ORDER BY cat.nome, forn.nome_fantasia;
-- 7 categorias × 6 fornecedores = 42 linhas

-- Uso prático: gerar série de datas (calendário)
SELECT
    generate_series(
        '2024-01-01'::DATE,
        '2024-12-31'::DATE,
        '1 day'::INTERVAL
    )::DATE AS data_calendario;

-- =============================================================================
-- PARTE 6: SELF JOIN — tabela unida com ela mesma
-- =============================================================================
-- Usado para dados hierárquicos (gerente → subordinado, categoria → subcategoria).

-- Adiciona coluna de gerente à tabela de funcionários
ALTER TABLE public.funcionarios
    ADD COLUMN IF NOT EXISTS gerente_id INT REFERENCES public.funcionarios(funcionario_id);

-- Self join: lista funcionários com seu gerente
SELECT
    f.funcionario_id,
    f.nome              AS funcionario,
    f.cargo,
    g.nome              AS gerente,          -- g é o mesmo funcionário na posição de gerente
    g.cargo             AS cargo_gerente
FROM       public.funcionarios f
LEFT JOIN  public.funcionarios g ON g.funcionario_id = f.gerente_id  -- join na mesma tabela
ORDER BY   g.nome NULLS FIRST, f.nome;

-- =============================================================================
-- PARTE 7: JOIN com múltiplas condições e não-equi joins
-- =============================================================================

-- JOIN com múltiplas condições (além da igualdade de IDs)
SELECT
    p.pedido_id,
    p.valor_total,
    pp.nome             AS produto,
    ip.quantidade,
    ip.preco_unitario
FROM       public.pedidos       p
INNER JOIN public.itens_pedido  ip ON ip.pedido_id = p.pedido_id
INNER JOIN public.produtos      pp ON pp.produto_id = ip.produto_id
                                   AND pp.ativo = TRUE   -- condição adicional no JOIN
WHERE p.data_pedido >= '2024-01-01';

-- Não-equi JOIN (condição de range — útil em janelas temporais)
-- Ex: categorizar pedidos em faixas de valor pré-definidas
CREATE TABLE IF NOT EXISTS public.faixas_valor (
    faixa_id   SERIAL PRIMARY KEY,
    descricao  VARCHAR(50),
    valor_min  NUMERIC(14,2),
    valor_max  NUMERIC(14,2)
);

INSERT INTO public.faixas_valor (descricao, valor_min, valor_max) VALUES
    ('Pequeno',  0,     100),
    ('Médio',    100,   500),
    ('Grande',   500,  2000),
    ('VIP',     2000, 99999);

SELECT
    p.pedido_id,
    p.valor_total,
    fv.descricao AS faixa
FROM       public.pedidos     p
INNER JOIN public.faixas_valor fv
    ON  p.valor_total >= fv.valor_min   -- não-equi: condição de range
    AND p.valor_total <  fv.valor_max
ORDER BY   p.valor_total;

-- =============================================================================
-- PARTE 8: JOIN com LATERAL (PostgreSQL) — subquery correlacionada no FROM
-- =============================================================================
-- LATERAL permite que uma subquery no FROM referencie colunas de tabelas anteriores.
-- Equivalente a um OUTER APPLY no SQL Server.

-- Para cada cliente, busca os 3 produtos mais comprados por ele
SELECT
    c.cliente_id,
    c.nome          AS cliente,
    top_prod.produto_nome,
    top_prod.vezes_comprado
FROM       public.clientes c
CROSS JOIN LATERAL (
    SELECT
        pp.nome     AS produto_nome,
        SUM(ip.quantidade) AS vezes_comprado
    FROM       public.pedidos      p
    INNER JOIN public.itens_pedido ip ON ip.pedido_id = p.pedido_id
    INNER JOIN public.produtos     pp ON pp.produto_id = ip.produto_id
    WHERE  p.cliente_id = c.cliente_id   -- referencia coluna do FROM externo
    GROUP BY pp.nome
    ORDER BY vezes_comprado DESC
    LIMIT 3
) AS top_prod
WHERE c.ativo = TRUE
ORDER BY c.cliente_id, top_prod.vezes_comprado DESC;

-- =============================================================================
-- PARTE 9: GUIA VISUAL DE JOINs
-- =============================================================================
/*
    TABELA A          TABELA B

  ┌──────────┐      ┌──────────┐
  │  A ∩ B   │      │          │
  │ INNER    │      │          │
  └──────────┘      └──────────┘
       ↑ somente a interseção

  ┌──────────┐      ┌──────────┐
  │ A + A∩B  │      │          │
  │ LEFT     │      │          │
  └──────────┘      └──────────┘
       ↑ tudo de A + matched de B

  ┌──────────┐      ┌──────────┐
  │          │      │ B + A∩B  │
  │   RIGHT  │      │          │
  └──────────┘      └──────────┘
                         ↑ tudo de B + matched de A

  ┌──────────┐      ┌──────────┐
  │ A + A∩B  │      │  B + A∩B │
  │          │ FULL │          │
  └──────────┘      └──────────┘
       ↑ tudo de ambos

  ┌──────────┐      ┌──────────┐
  │ A - A∩B  │      │          │   LEFT JOIN + WHERE B.id IS NULL
  │ ANTI LEFT│      │          │   (apenas A sem par em B)
  └──────────┘      └──────────┘
*/

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ INNER JOIN (interseção — só os que têm par)
-- ✓ LEFT JOIN (preserva esquerda)
-- ✓ RIGHT JOIN (preserva direita)
-- ✓ FULL OUTER JOIN (preserva ambos)
-- ✓ CROSS JOIN (produto cartesiano)
-- ✓ SELF JOIN (hierarquias)
-- ✓ JOIN com múltiplas condições (não-equi join)
-- ✓ LATERAL JOIN (subquery correlacionada no FROM)
-- ✓ Anti-join com LEFT JOIN + IS NULL
-- =============================================================================
-- Próximo arquivo: 04_group_by_having.sql
-- =============================================================================
