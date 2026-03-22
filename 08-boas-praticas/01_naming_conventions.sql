-- =============================================================================
-- MÓDULO 08 — BOAS PRÁTICAS
-- ARQUIVO: 01_naming_conventions.sql
-- TEMA: Convenções de nomenclatura e padronização de código SQL
-- =============================================================================

/*
=== GUIA DE NOMENCLATURA PARA PROJETOS DE DADOS ===

TABELAS:
  → snake_case (minúsculas com underline)
  → Substantivos no plural: clientes, pedidos, produtos
  → Prefixo por camada: raw_, stg_, dim_, fato_, vw_, mv_
  → Sem abreviações obscuras

COLUNAS:
  → snake_case
  → Substantivos descritivos: cliente_id, data_pedido, valor_total
  → Booleanos com prefixo flag_: flag_ativo, flag_atual, flag_fim_semana
  → Timestamps: criado_em, atualizado_em, excluido_em (sufixo _em)
  → Datas: data_nascimento, data_pedido (sufixo _em ou data_)
  → Chaves: sk_ (surrogate), nk_ (natural), fk_ (foreign key — opcional)

INDEXES:
  → idx_<tabela>_<coluna(s)>
  → Ex: idx_clientes_email, idx_pedidos_cliente_data

CONSTRAINTS:
  → pk_<tabela>            → pk_clientes
  → uq_<tabela>_<col>      → uq_clientes_email
  → chk_<tabela>_<regra>   → chk_pedidos_valor_positivo
  → fk_<tabela>_<ref>      → fk_pedidos_clientes

VIEWS:
  → vw_<descricao>         → vw_clientes_ativos
  → mv_<descricao>         → mv_resumo_vendas

FUNCTIONS/PROCEDURES:
  → fn_<verbo_substantivo> → fn_calcular_margem
  → sp_<verbo_substantivo> → sp_carga_dim_clientes

TRIGGERS:
  → trg_<tabela>_<descricao> → trg_clientes_timestamp

CTEs:
  → Nomes descritivos do que calculam: vendas_mensais, clientes_ativos
  → Não usar: a, b, c, t1, t2 (nomes genéricos)

=============================================================================
*/

-- =============================================================================
-- EXEMPLOS COMPARATIVOS: RUIM vs. BOM
-- =============================================================================

-- ─── RUIM: nomes genéricos e abreviações obscuras ────────────────────────────
/*
SELECT t1.nm, t1.eml, t2.vl
FROM tb_cli t1
JOIN ordr t2 ON t2.id_c = t1.id
WHERE t1.at = 1 AND t2.dt >= '2024-01-01';
*/

-- ─── BOM: nomes claros e self-documenting ─────────────────────────────────────
SELECT
    c.nome          AS cliente_nome,
    c.email         AS cliente_email,
    p.valor_total
FROM       public.clientes c
INNER JOIN public.pedidos  p ON p.cliente_id = c.cliente_id
WHERE      c.ativo = TRUE
  AND      p.data_pedido >= '2024-01-01';

-- =============================================================================
-- PARTE 2: FORMATAÇÃO DO CÓDIGO SQL
-- =============================================================================

/*
REGRAS DE FORMATAÇÃO:
  → Palavras-chave SQL em MAIÚSCULAS (SELECT, FROM, WHERE, JOIN, etc.)
  → Nomes de tabelas e colunas em minúsculas
  → Uma cláusula por linha (FROM na linha 2, WHERE na linha 3)
  → Virgulas NO INÍCIO da linha (mais fácil de comentar/descomentar)
  → Alinhamento: colunas do SELECT alinhadas
  → Indentação: 4 espaços por nível
  → Alias sempre com AS (explícito)
  → Tabelas sempre com alias de 1-2 letras significativas
*/

-- ─── RUIM: tudo numa linha, sem alinhamento ───────────────────────────────────
-- SELECT c.nome, c.email, p.valor_total, sp.codigo FROM clientes c join pedidos p on p.cliente_id=c.cliente_id join status_pedido sp on sp.status_id=p.status_id where c.ativo=true and p.data_pedido>='2024-01-01' order by p.valor_total desc limit 10

-- ─── BOM: formatado e legível ─────────────────────────────────────────────────
SELECT
    c.nome                          AS cliente_nome,
    c.email                         AS cliente_email,
    p.pedido_id,
    p.data_pedido,
    p.valor_total,
    sp.codigo                       AS status
FROM       public.clientes      c
INNER JOIN public.pedidos       p  ON p.cliente_id = c.cliente_id
INNER JOIN public.status_pedido sp ON sp.status_id = p.status_id
WHERE      c.ativo      = TRUE
  AND      p.data_pedido >= '2024-01-01'
ORDER BY   p.valor_total DESC
LIMIT 10;

-- =============================================================================
-- PARTE 3: COMENTÁRIOS ADEQUADOS
-- =============================================================================

-- Use comentários para explicar O POR QUÊ, não O QUÊ
-- (o código já mostra o QUÊ; o comentário deve explicar a intenção)

-- ─── RUIM: comentário óbvio ───────────────────────────────────────────────────
SELECT nome FROM public.clientes WHERE ativo = TRUE; -- seleciona nome dos clientes ativos

-- ─── BOM: comentário que agrega valor ────────────────────────────────────────
-- Exclui clientes em processo de anonimização LGPD
-- (email_anonimizado = TRUE indica que o processo ainda está em andamento)
SELECT nome, email
FROM   public.clientes
WHERE  ativo = TRUE
  AND  email_anonimizado = FALSE;

-- =============================================================================
-- PARTE 4: ANTI-PATTERNS — EVITE SEMPRE
-- =============================================================================

-- ─── ANTI-PATTERN 1: SELECT * em produção ────────────────────────────────────
-- RUIM: traz colunas desnecessárias, quebra com ALTER TABLE ADD COLUMN
-- SELECT * FROM public.clientes;

-- BOM: liste explicitamente as colunas necessárias
SELECT cliente_id, nome, email, uf FROM public.clientes;

-- ─── ANTI-PATTERN 2: NOT IN com NULL ─────────────────────────────────────────
-- PERIGOSO: se a subquery retornar NULL, NOT IN retorna FALSE para tudo!
-- RUIM:
-- SELECT * FROM clientes WHERE cliente_id NOT IN (SELECT cliente_id FROM pedidos);
-- (Se algum pedido tiver cliente_id NULL → retorna 0 linhas!)

-- BOM: use NOT EXISTS ou LEFT JOIN + IS NULL
SELECT c.*
FROM   public.clientes c
WHERE  NOT EXISTS (
    SELECT 1 FROM public.pedidos p WHERE p.cliente_id = c.cliente_id
);

-- ─── ANTI-PATTERN 3: FUNÇÕES em colunas indexadas no WHERE ──────────────────
-- RUIM: impede uso do índice em idx_clientes_email
-- SELECT * FROM clientes WHERE LOWER(email) = 'joao@email.com';
-- (A função LOWER() impede o índice em email de ser usado)

-- BOM: criar expression index OU garantir que os dados já estão em lower
-- (se os dados estiverem sempre em lower, o índice regular é usado)
SELECT * FROM public.clientes WHERE email = LOWER('Joao@Email.Com');
-- OU: usar o expression index idx_clientes_email_lower criado no módulo 04

-- ─── ANTI-PATTERN 4: OR em JOINs (impede otimização) ────────────────────────
-- RUIM:
-- SELECT * FROM a JOIN b ON (a.id = b.id1 OR a.id = b.id2);

-- BOM: use UNION
-- SELECT * FROM a JOIN b ON a.id = b.id1
-- UNION
-- SELECT * FROM a JOIN b ON a.id = b.id2;

-- ─── ANTI-PATTERN 5: LIKE com % no início (não usa índice B-tree) ─────────────
-- RUIM:
-- SELECT * FROM clientes WHERE nome LIKE '%Silva'; -- seq scan!

-- BOM: índice GIN com pg_trgm para buscas por substring
-- CREATE INDEX idx_clientes_nome_trgm ON clientes USING GIN (nome gin_trgm_ops);
-- SELECT * FROM clientes WHERE nome LIKE '%Silva'; -- agora usa o GIN!

-- ─── ANTI-PATTERN 6: Números mágicos ─────────────────────────────────────────
-- RUIM: o que significa status_id = 5?
-- SELECT * FROM pedidos WHERE status_id = 5;

-- BOM: use a tabela de lookup ou uma constante nomeada
SELECT * FROM public.pedidos
WHERE status_id = (SELECT status_id FROM public.status_pedido WHERE codigo = 'ENTREGUE');

-- ─── ANTI-PATTERN 7: String para comparar datas ──────────────────────────────
-- RUIM: pode ter problemas de locale/formato
-- SELECT * FROM pedidos WHERE data_pedido = '01/15/2024';

-- BOM: use tipos de data explícitos (ISO 8601)
SELECT * FROM public.pedidos WHERE data_pedido::DATE = '2024-01-15';
-- OU:
SELECT * FROM public.pedidos WHERE data_pedido::DATE = DATE '2024-01-15';

-- ─── ANTI-PATTERN 8: Implicit type casting ────────────────────────────────────
-- RUIM: comparar INT com VARCHAR sem cast
-- SELECT * FROM pedidos WHERE pedido_id = '123';  -- cast implícito = impreciso

-- BOM: cast explícito
SELECT * FROM public.pedidos WHERE pedido_id = 123;

-- =============================================================================
-- PARTE 5: CHECKLIST DE REVISÃO DE CÓDIGO SQL
-- =============================================================================
/*
Antes de fazer deploy de uma query ou script SQL, verifique:

CORREÇÃO:
  [ ] A query retorna os dados esperados? (valide com dados de teste)
  [ ] Há tratamento adequado de NULLs? (COALESCE, IS NULL, IS DISTINCT FROM)
  [ ] As condições de JOIN estão corretas? (LEFT vs INNER vs FULL)
  [ ] O HAVING filtra agrupamentos, não o WHERE de linhas? ✓

PERFORMANCE:
  [ ] Todas as colunas de JOIN e WHERE têm índice?
  [ ] Há EXPLAIN ANALYZE executado e analisado?
  [ ] Evita funções em colunas indexadas no WHERE?
  [ ] Usa LIMIT quando o resultado pode ser grande?

SEGURANÇA:
  [ ] Não há risco de SQL injection em queries dinâmicas?
  [ ] Operações destrutivas (DELETE, TRUNCATE, DROP) têm WHERE?
  [ ] Usuário da query tem apenas as permissões necessárias?

MANUTENIBILIDADE:
  [ ] Nomes de colunas e tabelas são descritivos?
  [ ] Aliases são claros e consistentes?
  [ ] Há comentário explicando a lógica de negócio?
  [ ] Código formatado e indentado corretamente?

IDEMPOTÊNCIA (para ETL):
  [ ] O script pode ser executado múltiplas vezes sem efeitos colaterais?
  [ ] Usa IF NOT EXISTS, ON CONFLICT, ou DELETE + INSERT?
  [ ] Há log de execução?
*/

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ Convenções de nomenclatura: tabelas, colunas, índices, constraints, views
-- ✓ Formatação de código SQL (legibilidade e manutenção)
-- ✓ Comentários que agregam valor (o por quê, não o o quê)
-- ✓ Anti-patterns a evitar: SELECT *, NOT IN com NULL, funções em WHERE indexado
-- ✓ OR em JOINs, LIKE com %, números mágicos, tipo errado em comparações
-- ✓ Checklist de revisão antes de deploy
-- =============================================================================
