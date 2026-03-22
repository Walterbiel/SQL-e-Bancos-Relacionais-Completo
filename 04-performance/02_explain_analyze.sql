-- =============================================================================
-- MÓDULO 04 — PERFORMANCE
-- ARQUIVO: 02_explain_analyze.sql
-- TEMA: EXPLAIN e EXPLAIN ANALYZE — lendo o plano de execução
-- =============================================================================
-- EXPLAIN: mostra o PLANO DE EXECUÇÃO da query (como o banco PLANEJA executar)
-- EXPLAIN ANALYZE: executa a query E mostra o plano com métricas reais
-- EXPLAIN (ANALYZE, BUFFERS): também mostra uso de cache (buffers)
--
-- Entender o plano de execução é a habilidade mais importante de performance!
-- =============================================================================

-- =============================================================================
-- PARTE 1: EXPLAIN BÁSICO — ENTENDENDO A SAÍDA
-- =============================================================================

-- Mostra o plano SEM executar (seguro para qualquer query)
EXPLAIN
SELECT * FROM public.clientes WHERE email = 'maria@email.com';

/*
Saída típica:
─────────────────────────────────────────────────────────────────────────────
Index Scan using idx_clientes_email on clientes  (cost=0.29..8.31 rows=1 width=245)
  Index Cond: ((email)::text = 'maria@email.com'::text)

Interpretação:
  cost=0.29..8.31   → custo estimado: 0.29 = startup, 8.31 = total
  rows=1            → estimativa de 1 linha retornada
  width=245         → largura média em bytes de cada linha
─────────────────────────────────────────────────────────────────────────────
*/

-- =============================================================================
-- PARTE 2: TIPOS DE SCANS (como o banco acessa os dados)
-- =============================================================================

-- SEQ SCAN (Sequential Scan): lê TODA a tabela linha por linha
-- Quando usar: tabelas pequenas, ou quando busca retorna >10-15% das linhas
EXPLAIN SELECT * FROM public.categorias;
-- → Seq Scan (7 linhas — tabela pequena, seq scan é mais eficiente)

-- INDEX SCAN: navega pelo índice e depois acessa a tabela
-- Quando usar: busca retorna poucas linhas (<1-5% da tabela)
EXPLAIN SELECT * FROM public.clientes WHERE email = 'teste@email.com';
-- → Index Scan using idx_clientes_email

-- INDEX ONLY SCAN: satisfaz a query APENAS com o índice (sem ir à tabela)
-- Requer: covering index (INCLUDE) ou que todas as colunas do SELECT estejam no índice
EXPLAIN
SELECT cliente_id, email FROM public.clientes WHERE email LIKE 'a%';
-- → Index Only Scan (se idx_clientes_email cobrir cliente_id e email)

-- BITMAP INDEX SCAN + BITMAP HEAP SCAN: intermediário entre seq e index scan
-- Bom para queries que retornam de 1% a 10% das linhas
EXPLAIN
SELECT * FROM public.pedidos
WHERE data_pedido BETWEEN '2024-01-01' AND '2024-03-31';

-- =============================================================================
-- PARTE 3: EXPLAIN ANALYZE — COM MÉTRICAS REAIS
-- =============================================================================
-- ANALYZE: executa a query e compara estimativas com realidade
-- Se estimativa ≠ realidade → estatísticas desatualizadas (rode ANALYZE na tabela)

EXPLAIN ANALYZE
SELECT
    c.nome,
    COUNT(p.pedido_id)  AS total_pedidos,
    SUM(p.valor_total)  AS receita
FROM       public.clientes c
INNER JOIN public.pedidos  p ON p.cliente_id = c.cliente_id
WHERE      c.uf = 'SP'
GROUP BY   c.nome
HAVING     SUM(p.valor_total) > 1000
ORDER BY   receita DESC
LIMIT 10;

/*
Saída com ANALYZE:
─────────────────────────────────────────────────────────────────────────────
Limit  (cost=450.12..450.14 rows=10 width=246) (actual time=8.234..8.236 rows=10 loops=1)
  -> Sort  (cost=450.12..450.62 rows=200 width=246) (actual time=8.233..8.234 rows=10 loops=1)
    -> HashAggregate  (cost=440.00..442.00 rows=200 width=246) (actual time=8.100..8.180 rows=42 loops=1)
      -> Hash Join  (cost=150.00..420.00 rows=2000 width=154) (actual time=1.234..7.890 rows=1850 loops=1)
        Hash Cond: (p.cliente_id = c.cliente_id)
        -> Seq Scan on pedidos p  (cost=0.00..250.00 rows=5000 width=42) (actual time=0.012..3.456 rows=5000 loops=1)
        -> Hash  (cost=100.00..100.00 rows=4000 width=112) (actual time=1.000..1.000 rows=3500 loops=1)
          -> Index Scan on clientes c  (cost=0.29..100.00 rows=4000 width=112) (actual time=0.020..0.980 rows=3500 loops=1)
                Index Cond: (uf = 'SP')

Planning Time: 0.456 ms      ← tempo para criar o plano
Execution Time: 8.350 ms     ← tempo total de execução

Interpretação:
  actual time=X..Y    → X=tempo para 1ª linha, Y=tempo total
  rows=N              → linhas realmente retornadas (compare com estimativa!)
  loops=N             → vezes que o nó foi executado (nested loop)
─────────────────────────────────────────────────────────────────────────────
*/

-- =============================================================================
-- PARTE 4: EXPLAIN COM BUFFERS — USO DE CACHE
-- =============================================================================

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT p.pedido_id, c.nome, p.valor_total
FROM   public.pedidos  p
JOIN   public.clientes c ON c.cliente_id = p.cliente_id
WHERE  p.data_pedido > '2024-01-01';

/*
Com BUFFERS você vê:
  Buffers: shared hit=150 read=50
    → shared hit=150: 150 páginas vieram do cache (rápido)
    → read=50: 50 páginas lidas do disco (lento)

  Se hit/(hit+read) < 0.9: cache ineficiente → ajuste shared_buffers
*/

-- =============================================================================
-- PARTE 5: TIPOS DE JOIN NO PLANO
-- =============================================================================

/*
NESTED LOOP JOIN:
  → Para cada linha de A, busca linhas correspondentes em B via índice
  → Bom quando A é pequena e B tem índice na coluna de join
  → Ruim quando ambas as tabelas são grandes

HASH JOIN:
  → Constrói uma hash table de B na memória, depois varre A
  → Bom para tabelas médias/grandes sem índice na coluna de join
  → Requer memória (work_mem)

MERGE JOIN:
  → Ambas as entradas devem estar ordenadas pela coluna de join
  → Muito eficiente quando há índices em ambos os lados
  → Usado em joins de colunas com índice
*/

-- Force um tipo de join para comparar performance (educacional)
SET enable_nestloop = OFF;   -- desabilita nested loop
EXPLAIN ANALYZE
SELECT * FROM public.pedidos p JOIN public.clientes c ON c.cliente_id = p.cliente_id
LIMIT 100;

SET enable_nestloop = ON;    -- reabilita

-- =============================================================================
-- PARTE 6: LENDO O PLANO — O QUE PROCURAR
-- =============================================================================

/*
SINAIS DE ALERTA no plano de execução:

1. Seq Scan em tabela grande
   → Falta de índice ou query retorna muitas linhas
   → Solução: adicionar índice ou reescrever a query

2. Estimativa muito diferente da realidade (rows estimated vs actual)
   → rows=1000 estimado, rows=50000 real → estatísticas ruins
   → Solução: ANALYZE tabela; ou aumentar default_statistics_target

3. Sort sem índice (Sort node presente)
   → ORDER BY em coluna sem índice
   → Solução: adicionar índice na coluna de ordenação

4. Hash Join com muito uso de disco (Batches > 1)
   → work_mem insuficiente → spill para disco
   → Solução: aumentar work_mem para a sessão: SET work_mem = '256MB';

5. Nested Loop com muitos loops
   → loops=10000 → a query interna é executada 10000 vezes
   → Pode ser problemático; considere reescrever com JOIN ou CTE

6. Filter após Scan (filtra depois de buscar)
   → O índice não cobriu o filtro completamente
   → Solução: criar índice na coluna filtrada
*/

-- =============================================================================
-- PARTE 7: FERRAMENTAS DE DIAGNÓSTICO
-- =============================================================================

-- ANALYZE: atualiza as estatísticas usadas pelo planner
ANALYZE public.clientes;
ANALYZE public.pedidos;
ANALYZE;   -- analisa todo o banco

-- VACUUM: limpa registros mortos (após muitos DELETEs/UPDATEs)
VACUUM ANALYZE public.pedidos;        -- limpa + atualiza estatísticas
VACUUM (FULL) public.pedidos;         -- compacta fisicamente (bloqueia a tabela!)
VACUUM ANALYZE;                        -- todo o banco

-- Verificar estatísticas do planner para uma coluna
SELECT
    attname        AS coluna,
    n_distinct     AS valores_distintos,   -- -1 = todos únicos, >0 = estimativa
    correlation    AS correlacao           -- 1 = ordenado, 0 = aleatório, -1 = reverso
FROM pg_stats
WHERE schemaname = 'public'
  AND tablename  = 'clientes'
ORDER BY attname;

-- Verificar tabelas com muitos "dead tuples" (necessitam VACUUM)
SELECT
    schemaname,
    relname             AS tabela,
    n_live_tup          AS linhas_vivas,
    n_dead_tup          AS linhas_mortas,
    ROUND(100.0 * n_dead_tup / NULLIF(n_live_tup + n_dead_tup, 0), 2) AS pct_mortas,
    last_vacuum,
    last_autovacuum,
    last_analyze,
    last_autoanalyze
FROM pg_stat_user_tables
WHERE schemaname = 'public'
ORDER BY n_dead_tup DESC;

-- =============================================================================
-- PARTE 8: CONFIGURAÇÕES DE PERFORMANCE
-- =============================================================================

-- Mostra configurações relevantes para performance
SHOW work_mem;           -- memória por operação de sort/hash (padrão: 4MB)
SHOW shared_buffers;     -- cache compartilhado (padrão: 128MB — recomendado: 25% RAM)
SHOW effective_cache_size; -- estimativa do cache do SO (para o planner)

-- Aumenta work_mem para uma sessão específica (sessão pesada de análise)
SET work_mem = '256MB';
-- Executa a query pesada...
RESET work_mem;   -- volta ao padrão

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ EXPLAIN: plano sem executar
-- ✓ EXPLAIN ANALYZE: plano + tempo real de execução
-- ✓ EXPLAIN (ANALYZE, BUFFERS): + uso de cache
-- ✓ Tipos de scan: Seq Scan, Index Scan, Index Only Scan, Bitmap Scan
-- ✓ Tipos de join: Nested Loop, Hash Join, Merge Join
-- ✓ Como ler o plano: cost, rows, actual time, loops
-- ✓ Sinais de alerta no plano (seq scan, estimativas ruins, sort sem índice)
-- ✓ ANALYZE e VACUUM para manutenção de estatísticas
-- ✓ Configurações: work_mem, shared_buffers
-- =============================================================================
