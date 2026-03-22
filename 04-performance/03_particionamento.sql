-- =============================================================================
-- MÓDULO 04 — PERFORMANCE
-- ARQUIVO: 03_particionamento.sql
-- TEMA: Particionamento de Tabelas
-- =============================================================================
-- PARTICIONAMENTO divide fisicamente uma tabela grande em partes menores
-- chamadas partições. Para o usuário final, parece uma única tabela.
--
-- BENEFÍCIOS:
--   → Queries que filtram pela coluna de partição varrem MENOS dados
--   → Manutenção mais fácil (DROP partition = remove apenas uma parte)
--   → Possibilidade de particionar em tablespaces diferentes (armazenamento)
--   → VACUUM/ANALYZE mais rápido por partição
--
-- TIPOS:
--   → RANGE: por intervalo (data, ID)   ← mais comum em engenharia de dados
--   → LIST: por lista de valores (UF, status)
--   → HASH: por função hash (distribuição uniforme)
-- =============================================================================

-- =============================================================================
-- PARTE 1: PARTICIONAMENTO POR RANGE (mais comum — por data)
-- =============================================================================

-- Tabela de eventos de usuário (pode ter bilhões de linhas)
CREATE TABLE IF NOT EXISTS public.eventos_usuario (
    evento_id       BIGSERIAL,
    usuario_id      INT             NOT NULL,
    tipo_evento     VARCHAR(50)     NOT NULL,   -- 'click', 'compra', 'login', etc.
    payload         JSONB,
    ip_origem       INET,
    criado_em       TIMESTAMPTZ     NOT NULL DEFAULT NOW()
) PARTITION BY RANGE (criado_em);   -- particiona pelo timestamp

COMMENT ON TABLE public.eventos_usuario IS
    'Eventos de usuário particionados mensalmente por criado_em.';

-- Cria partições mensais
CREATE TABLE IF NOT EXISTS public.eventos_usuario_2024_01
    PARTITION OF public.eventos_usuario
    FOR VALUES FROM ('2024-01-01 00:00:00+00') TO ('2024-02-01 00:00:00+00');

CREATE TABLE IF NOT EXISTS public.eventos_usuario_2024_02
    PARTITION OF public.eventos_usuario
    FOR VALUES FROM ('2024-02-01 00:00:00+00') TO ('2024-03-01 00:00:00+00');

CREATE TABLE IF NOT EXISTS public.eventos_usuario_2024_03
    PARTITION OF public.eventos_usuario
    FOR VALUES FROM ('2024-03-01 00:00:00+00') TO ('2024-04-01 00:00:00+00');

-- Partição "padrão" (captura valores fora de qualquer outra partição)
CREATE TABLE IF NOT EXISTS public.eventos_usuario_outros
    PARTITION OF public.eventos_usuario DEFAULT;

-- Índices: criados em cada partição automaticamente quando criados na tabela pai
CREATE INDEX IF NOT EXISTS idx_eventos_usuario_id
    ON public.eventos_usuario(usuario_id, criado_em);

CREATE INDEX IF NOT EXISTS idx_eventos_tipo
    ON public.eventos_usuario(tipo_evento, criado_em);

-- =============================================================================
-- PARTE 2: PARTITION PRUNING — O MAGIC DO PARTICIONAMENTO
-- =============================================================================
-- Quando a query filtra pela coluna de partição, o banco ELIMINA as partições
-- irrelevantes automaticamente. Isso é chamado de "partition pruning".

-- Esta query só vasculha a partição de janeiro/2024:
EXPLAIN SELECT *
FROM   public.eventos_usuario
WHERE  criado_em >= '2024-01-01'
  AND  criado_em <  '2024-02-01';
-- → O plano mostrará apenas: "eventos_usuario_2024_01"
-- → As demais partições são ignoradas!

-- Esta query verifica TODAS as partições (sem filtro temporal = sem pruning):
EXPLAIN SELECT COUNT(*) FROM public.eventos_usuario;
-- → O plano mostrará TODAS as partições sendo escaneadas

-- =============================================================================
-- PARTE 3: PARTICIONAMENTO POR LIST
-- =============================================================================

-- Tabela de transações particionada por status de pagamento
CREATE TABLE IF NOT EXISTS public.transacoes (
    transacao_id    BIGSERIAL,
    pedido_id       INT         NOT NULL,
    valor           NUMERIC(14,2) NOT NULL,
    metodo          VARCHAR(30),
    status          VARCHAR(20) NOT NULL,
    criado_em       TIMESTAMP   NOT NULL DEFAULT NOW()
) PARTITION BY LIST (status);

-- Cada partição recebe um conjunto de valores do campo 'status'
CREATE TABLE IF NOT EXISTS public.transacoes_aprovadas
    PARTITION OF public.transacoes
    FOR VALUES IN ('aprovado', 'confirmado');

CREATE TABLE IF NOT EXISTS public.transacoes_pendentes
    PARTITION OF public.transacoes
    FOR VALUES IN ('pendente', 'processando');

CREATE TABLE IF NOT EXISTS public.transacoes_rejeitadas
    PARTITION OF public.transacoes
    FOR VALUES IN ('recusado', 'expirado', 'estornado');

-- =============================================================================
-- PARTE 4: PARTICIONAMENTO POR HASH (distribuição uniforme)
-- =============================================================================
-- Ideal quando não há coluna temporal natural, mas a tabela é muito grande.
-- Distribui linhas uniformemente entre N partições.

CREATE TABLE IF NOT EXISTS public.sessoes_usuario (
    sessao_id       UUID            NOT NULL DEFAULT uuid_generate_v4(),
    usuario_id      INT             NOT NULL,
    dados_sessao    JSONB,
    iniciado_em     TIMESTAMP       NOT NULL DEFAULT NOW()
) PARTITION BY HASH (usuario_id);   -- distribui por hash do usuario_id

-- 4 partições (módulo 4)
CREATE TABLE IF NOT EXISTS public.sessoes_usuario_p0
    PARTITION OF public.sessoes_usuario
    FOR VALUES WITH (MODULUS 4, REMAINDER 0);

CREATE TABLE IF NOT EXISTS public.sessoes_usuario_p1
    PARTITION OF public.sessoes_usuario
    FOR VALUES WITH (MODULUS 4, REMAINDER 1);

CREATE TABLE IF NOT EXISTS public.sessoes_usuario_p2
    PARTITION OF public.sessoes_usuario
    FOR VALUES WITH (MODULUS 4, REMAINDER 2);

CREATE TABLE IF NOT EXISTS public.sessoes_usuario_p3
    PARTITION OF public.sessoes_usuario
    FOR VALUES WITH (MODULUS 4, REMAINDER 3);

-- =============================================================================
-- PARTE 5: GERENCIAMENTO DE PARTIÇÕES
-- =============================================================================

-- Adicionar nova partição (ex: mês de abril 2024)
CREATE TABLE IF NOT EXISTS public.eventos_usuario_2024_04
    PARTITION OF public.eventos_usuario
    FOR VALUES FROM ('2024-04-01 00:00:00+00') TO ('2024-05-01 00:00:00+00');

-- DETACH: separa a partição da tabela pai (ela continua existindo como tabela)
-- Útil para arquivamento ou análise isolada
ALTER TABLE public.eventos_usuario
    DETACH PARTITION public.eventos_usuario_2024_01;
-- A partição 'eventos_usuario_2024_01' agora é uma tabela autônoma

-- ATTACH: anexa uma tabela existente como partição
-- (a tabela deve ter a mesma estrutura e os dados devem obedecer os limites)
ALTER TABLE public.eventos_usuario
    ATTACH PARTITION public.eventos_usuario_2024_01
    FOR VALUES FROM ('2024-01-01 00:00:00+00') TO ('2024-02-01 00:00:00+00');

-- DROP partition: remove APENAS uma partição (mais rápido que DELETE de muitos dados)
-- DROP TABLE public.eventos_usuario_2024_01;
-- MUITO mais rápido que: DELETE FROM eventos_usuario WHERE criado_em < '2024-02-01'

-- =============================================================================
-- PARTE 6: AUTOMAÇÃO DE PARTIÇÕES (pg_partman)
-- =============================================================================
/*
Para produção, use a extensão pg_partman:
  → Cria partições automaticamente conforme necessário
  → Mantém N partições futuras pré-criadas
  → Remove partições antigas conforme política de retenção

Instalação: CREATE EXTENSION pg_partman;

Configuração básica:
SELECT partman.create_parent(
    p_parent_table   => 'public.eventos_usuario',
    p_control        => 'criado_em',
    p_type           => 'native',
    p_interval       => 'monthly',
    p_premake        => 3      -- cria 3 meses à frente
);

-- Executa manutenção (normalmente via cron diário):
SELECT partman.run_maintenance();
*/

-- =============================================================================
-- PARTE 7: VERIFICAÇÃO DO PARTICIONAMENTO
-- =============================================================================

-- Lista partições de uma tabela pai
SELECT
    parent.relname                  AS tabela_pai,
    child.relname                   AS particao,
    pg_size_pretty(pg_relation_size(child.oid)) AS tamanho,
    pg_get_expr(child.relpartbound, child.oid) AS limites
FROM pg_inherits
JOIN pg_class parent ON parent.oid = pg_inherits.inhparent
JOIN pg_class child  ON child.oid  = pg_inherits.inhrelid
WHERE parent.relname = 'eventos_usuario'
ORDER BY child.relname;

-- Tamanho total vs. tamanho por partição
SELECT
    relname         AS particao,
    pg_size_pretty(pg_total_relation_size(relid)) AS tamanho_total,
    n_live_tup      AS linhas_vivas
FROM pg_stat_user_tables
WHERE relname LIKE 'eventos_usuario%'
ORDER BY relname;

-- =============================================================================
-- RESUMO DO MÓDULO
-- =============================================================================
-- ✓ RANGE partitioning: por intervalo de datas (mais comum)
-- ✓ LIST partitioning: por conjunto de valores
-- ✓ HASH partitioning: distribuição uniforme
-- ✓ Partition pruning: otimização automática por filtros
-- ✓ Gestão: CREATE, DETACH, ATTACH, DROP de partições
-- ✓ Índices em tabelas particionadas
-- ✓ Introdução ao pg_partman para automação
-- ✓ Monitoramento: tamanho e linhas por partição
-- =============================================================================
