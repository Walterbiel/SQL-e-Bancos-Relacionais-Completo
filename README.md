# SQL para Engenharia de Dados

Repositório educacional completo de SQL para Engenharia de Dados em bancos relacionais. Material desenvolvido para uso em aulas e consulta pelos alunos — do básico ao avançado, com exemplos comentados linha a linha.

---

## Sumário

- [Visão Geral](#visão-geral)
- [Para Quem é Este Repositório](#para-quem-é-este-repositório)
- [Arquitetura do Projeto](#arquitetura-do-projeto)
- [Estrutura de Pastas](#estrutura-de-pastas)
- [Banco de Dados de Exemplo](#banco-de-dados-de-exemplo)
- [Como Configurar o Ambiente](#como-configurar-o-ambiente)
- [Como Estudar este Material](#como-estudar-este-material)
- [Módulos do Curso](#módulos-do-curso)
- [Roadmap de Aprendizado](#roadmap-de-aprendizado)
- [Tecnologias Utilizadas](#tecnologias-utilizadas)
- [Boas Práticas Aplicadas](#boas-práticas-aplicadas)
- [Possíveis Melhorias](#possíveis-melhorias)
- [Autor](#autor)

---

## Visão Geral

Este repositório cobre **todos os tópicos de SQL relevantes para um Engenheiro de Dados** trabalhando com bancos relacionais. Cada arquivo é um script SQL completo, funcional e comentado com nível pedagógico — explicando não apenas o *o quê*, mas o *por quê* de cada decisão.

O material usa **PostgreSQL 14+** como banco principal, com notas de adaptação para MySQL e SQL Server quando relevante.

---

## Para Quem é Este Repositório

| Perfil | Como usar |
|--------|-----------|
| **Alunos iniciantes** | Siga a ordem dos módulos (01 → 08). Cada arquivo é autocontido com explicações completas. |
| **Alunos intermediários** | Use como referência. Pule para o módulo do tópico que está estudando. |
| **Profissionais** | Use como template e referência rápida para soluções de pipeline, ETL e DW. |
| **Instrutores** | Base de exemplos prontos para aulas. Scripts organizados por tema e dificuldade. |

---

## Arquitetura do Projeto

O material simula o ciclo completo de dados em uma empresa de e-commerce:

```
┌─────────────────────────────────────────────────────────────────┐
│                    SISTEMA OLTP (e-commerce)                     │
│         clientes, pedidos, produtos, fornecedores                │
└──────────────────────────────┬──────────────────────────────────┘
                               │
                    ┌──────────▼──────────┐
                    │    CAMADA RAW        │
                    │  Dados brutos        │
                    │  (schema: raw)       │
                    └──────────┬──────────┘
                               │ Extract
                    ┌──────────▼──────────┐
                    │  CAMADA STAGING      │
                    │  Dados limpos        │
                    │  (schema: staging)   │
                    └──────────┬──────────┘
                               │ Transform + Load
                    ┌──────────▼──────────┐
                    │   DATA WAREHOUSE     │
                    │  Star Schema         │
                    │  (schema: dw)        │
                    │  fato_vendas         │
                    │  dim_clientes        │
                    │  dim_produtos        │
                    │  dim_tempo           │
                    │  dim_canal           │
                    └─────────────────────┘
```

---

## Estrutura de Pastas

```
📁 SQL para Engenharia de Dados/
│
├── 📄 README.md                        ← Este arquivo
│
├── 📁 database/                        ← Setup inicial do banco
│   ├── 00_setup.sql                   ← EXECUTE PRIMEIRO: cria banco e schemas
│   └── schema_completo.sql            ← Cria todas as tabelas de exemplo
│
├── 📁 01-fundamentos/                  ← Linguagem SQL base
│   ├── 📁 01-ddl/                     ← CREATE, ALTER, DROP
│   │   ├── 01_create_tables.sql       ← Tipos de dados, constraints
│   │   ├── 02_alter_tables.sql        ← Modificar estrutura existente
│   │   └── 03_drop_tables.sql         ← Remover objetos com segurança
│   ├── 📁 02-dml/                     ← INSERT, UPDATE, DELETE, MERGE
│   │   ├── 01_insert.sql              ← Inserção simples, batch, UPSERT
│   │   ├── 02_update.sql              ← Atualização segura e em lotes
│   │   ├── 03_delete.sql              ← Remoção, soft delete, TRUNCATE
│   │   └── 04_merge.sql               ← MERGE/UPSERT para ETL
│   ├── 📁 03-dql/                     ← SELECT e todas as cláusulas
│   │   ├── 01_select_basico.sql       ← SELECT, WHERE, ORDER BY, CASE
│   │   ├── 02_filtros_where.sql       ← GROUP BY, HAVING, ROLLUP, CUBE
│   │   ├── 03_joins.sql               ← Todos os tipos de JOIN
│   │   └── 05_subqueries.sql          ← Subqueries e operadores de conjunto
│   ├── 📁 04-dcl/                     ← GRANT, REVOKE, RLS
│   │   └── 01_grant_revoke.sql        ← Controle de acesso completo
│   └── 📁 05-tcl/                     ← Transações
│       └── 01_transactions.sql        ← BEGIN, COMMIT, SAVEPOINT, ACID
│
├── 📁 02-modelagem/                    ← Modelagem de dados
│   ├── 01_normalizacao.sql            ← 1FN, 2FN, 3FN, BCNF
│   └── 02_modelo_dimensional.sql      ← Star Schema, dimensões, tabela fato
│
├── 📁 03-objetos-avancados/            ← Objetos do banco
│   ├── 01_views.sql                   ← Views e Materialized Views
│   ├── 02_stored_procedures.sql       ← Functions e Procedures em PL/pgSQL
│   └── 04_triggers.sql                ← Gatilhos automáticos
│
├── 📁 04-performance/                  ← Otimização e performance
│   ├── 01_indices.sql                 ← B-tree, GIN, BRIN, parcial, cobridor
│   ├── 02_explain_analyze.sql         ← Lendo o plano de execução
│   └── 03_particionamento.sql         ← RANGE, LIST, HASH partitioning
│
├── 📁 05-sql-avancado/                 ← SQL de alta performance analítica
│   ├── 01_ctes.sql                    ← CTEs, recursivos, CTE com DML
│   └── 02_window_functions.sql        ← ROW_NUMBER, RANK, LAG, LEAD, etc.
│
├── 📁 06-etl-com-sql/                  ← Pipelines ETL em SQL puro
│   └── 04_pipeline_completo.sql       ← ETL completo com log e validação
│
├── 📁 07-data-warehouse/               ← Data Warehouse
│   └── 03_scd_tipo1_tipo2.sql         ← SCD Tipo 1, 2 e 3
│
└── 📁 08-boas-praticas/                ← Padrões e qualidade
    └── 01_naming_conventions.sql      ← Nomenclatura, formatação, anti-patterns
```

---

## Banco de Dados de Exemplo

O repositório usa um **e-commerce fictício** como domínio de negócio. Este contexto é familiar, realista e cobre todos os cenários necessários:

| Tabela | Descrição |
|--------|-----------|
| `clientes` | Cadastro de clientes com dados demográficos |
| `produtos` | Catálogo de produtos com categorias e fornecedores |
| `categorias` | Hierarquia de categorias de produtos |
| `fornecedores` | Parceiros de fornecimento |
| `pedidos` | Cabeçalho dos pedidos de venda |
| `itens_pedido` | Linhas de produto por pedido |
| `pagamentos` | Registro de pagamentos por gateway |
| `status_pedido` | Domínio de estados do pedido |
| `regioes` | Regiões geográficas do Brasil |
| `log_pedidos` | Auditoria de mudanças de status |

**No DW (schema `dw`):**

| Tabela | Descrição |
|--------|-----------|
| `dim_tempo` | Dimensão tempo com todos os dias de 2020-2029 |
| `dim_clientes` | Dimensão cliente com SCD Tipo 2 |
| `dim_produtos` | Dimensão produto |
| `dim_canal` | Dimensão canal de venda |
| `fato_vendas` | Tabela fato particionada por ano |

---

## Como Configurar o Ambiente

### Pré-requisitos

- [PostgreSQL 14+](https://www.postgresql.org/download/)
- [pgAdmin 4](https://www.pgadmin.org/) ou [DBeaver](https://dbeaver.io/) (recomendado)
- Ou [psql](https://www.postgresql.org/docs/current/app-psql.html) (linha de comando)

### Instalação passo a passo

**1. Clone o repositório:**
```bash
git clone https://github.com/seu-usuario/sql-para-engenharia-de-dados.git
cd sql-para-engenharia-de-dados

```

**2. Crie o banco de dados:**
```bash
# Via psql (linha de comando)
psql -U postgres -f "database/00_setup.sql"

# Ou conecte ao PostgreSQL e execute:
# \i 'C:/caminho/para/database/00_setup.sql'
```

**3. Crie as tabelas de exemplo:**
```bash
psql -U postgres -d engenharia_dados -f "database/schema_completo.sql"
```

**4. (Opcional) Gere dados fictícios:**
```sql
-- Execute no banco engenharia_dados:
-- Os scripts de INSERT nos módulos de DML já inserem dados de exemplo.
```

---

## Como Estudar este Material

### Ordem recomendada para iniciantes

```
database/00_setup.sql           → Cria o banco
database/schema_completo.sql    → Cria as tabelas
       ↓
01-fundamentos/01-ddl/          → Entenda como as tabelas são criadas
01-fundamentos/02-dml/          → Aprenda a inserir e modificar dados
01-fundamentos/03-dql/          → Domine o SELECT
       ↓
02-modelagem/                   → Entenda como modelar bem os dados
       ↓
03-objetos-avancados/           → Views, Functions, Triggers
       ↓
04-performance/                 → Índices e otimização
       ↓
05-sql-avancado/                → CTEs e Window Functions
       ↓
06-etl-com-sql/                 → Pipeline ETL completo
07-data-warehouse/              → Star Schema e SCD
       ↓
08-boas-praticas/               → Consolidação e boas práticas
```

### Dicas de estudo

- Execute cada script no banco após lê-lo
- Leia os comentários — eles explicam cada decisão
- Modifique os exemplos e observe os resultados
- Use `EXPLAIN ANALYZE` nos seus próprios SELECTs para desenvolver o instinto de performance

---

## Módulos do Curso

### Módulo 01 — Fundamentos SQL

| Arquivo | Tópicos |
|---------|---------|
| `01-ddl/01_create_tables.sql` | Tipos de dados, PRIMARY KEY, FOREIGN KEY, CHECK, DEFAULT, UNIQUE, colunas geradas, particionamento |
| `01-ddl/02_alter_tables.sql` | ADD/DROP/RENAME COLUMN, ALTER TYPE, SET DEFAULT, ADD CONSTRAINT |
| `01-ddl/03_drop_tables.sql` | DROP TABLE, TRUNCATE, soft delete, checklist de segurança |
| `02-dml/01_insert.sql` | INSERT simples, batch, RETURNING, ON CONFLICT (UPSERT), INSERT SELECT |
| `02-dml/02_update.sql` | UPDATE com expressões, subquery, FROM, CTE, RETURNING, bulk update |
| `02-dml/03_delete.sql` | DELETE com subquery, USING, soft delete, LGPD |
| `02-dml/04_merge.sql` | MERGE SQL padrão, SCD, pipelines ETL |
| `03-dql/01_select_basico.sql` | SELECT, aliases, funções de texto/data/número, CASE, COALESCE, NULLIF |
| `03-dql/02_filtros_where.sql` | Agregações, GROUP BY, HAVING, ROLLUP, CUBE, GROUPING SETS, FILTER |
| `03-dql/03_joins.sql` | INNER, LEFT, RIGHT, FULL, CROSS, SELF, LATERAL, não-equi join |
| `03-dql/05_subqueries.sql` | Escalar, tabela derivada, correlacionada, UNION, INTERSECT, EXCEPT |
| `04-dcl/01_grant_revoke.sql` | ROLE, GRANT, REVOKE, DEFAULT PRIVILEGES, Row Level Security |
| `05-tcl/01_transactions.sql` | ACID, BEGIN/COMMIT/ROLLBACK, SAVEPOINT, isolamento, deadlock |

### Módulo 02 — Modelagem

| Arquivo | Tópicos |
|---------|---------|
| `01_normalizacao.sql` | 0FN → 1FN → 2FN → 3FN → BCNF, quando desnormalizar |
| `02_modelo_dimensional.sql` | Star Schema, dim_tempo, surrogate key, natural key, tabela fato |

### Módulo 03 — Objetos Avançados

| Arquivo | Tópicos |
|---------|---------|
| `01_views.sql` | VIEW simples, complexa, updatable, WITH CHECK OPTION, MATERIALIZED VIEW |
| `02_stored_procedures.sql` | FUNCTION escalar, RETURNS TABLE, PROCEDURE, cursor, batches |
| `04_triggers.sql` | BEFORE/AFTER, FOR EACH ROW, auditoria, INSTEAD OF, SECURITY DEFINER |

### Módulo 04 — Performance

| Arquivo | Tópicos |
|---------|---------|
| `01_indices.sql` | B-tree, UNIQUE, partial, covering (INCLUDE), expression, GIN, BRIN |
| `02_explain_analyze.sql` | Seq Scan, Index Scan, Hash Join, Nested Loop, sinais de alerta |
| `03_particionamento.sql` | RANGE, LIST, HASH, partition pruning, DETACH/ATTACH |

### Módulo 05 — SQL Avançado

| Arquivo | Tópicos |
|---------|---------|
| `01_ctes.sql` | WITH simples, múltiplos CTEs, recursivo (hierarquias), CTE com DML |
| `02_window_functions.sql` | ROW_NUMBER, RANK, DENSE_RANK, NTILE, LAG, LEAD, média móvel, percentis |

### Módulo 06 — ETL com SQL

| Arquivo | Tópicos |
|---------|---------|
| `04_pipeline_completo.sql` | Arquitetura 3 camadas, extração incremental, transformação, carga, log |

### Módulo 07 — Data Warehouse

| Arquivo | Tópicos |
|---------|---------|
| `03_scd_tipo1_tipo2.sql` | SCD Tipo 0, 1, 2 e 3, time travel queries, procedure de carga SCD2 |

### Módulo 08 — Boas Práticas

| Arquivo | Tópicos |
|---------|---------|
| `01_naming_conventions.sql` | Nomenclatura, formatação, anti-patterns, checklist de revisão |

---

## Roadmap de Aprendizado

```
INICIANTE                    INTERMEDIÁRIO               AVANÇADO
─────────                    ─────────────               ────────
DDL (CREATE/ALTER/DROP)  →   JOINs complexos         →   Window Functions
INSERT/UPDATE/DELETE     →   Subqueries              →   CTEs recursivos
SELECT básico            →   GROUP BY / HAVING        →   Particionamento
WHERE / ORDER BY         →   Views                   →   EXPLAIN ANALYZE
Tipos de dados           →   Stored Procedures       →   Materializ. Views
Constraints              →   Triggers                →   ETL completo
Transações (TCL)         →   Índices                 →   SCD Tipo 2
DCL (permissões)         →   Normalização            →   Star Schema
                         →   MERGE/UPSERT            →   Pipeline de dados
                         →   Modelagem dimensional    →   Otimização avançada
```

---

## Tecnologias Utilizadas

| Tecnologia | Versão | Propósito |
|------------|--------|-----------|
| **PostgreSQL** | 14+ | Banco relacional principal |
| **PL/pgSQL** | — | Linguagem procedural para functions/procedures |
| **pgAdmin 4** | 7+ | Interface gráfica (opcional) |
| **DBeaver** | — | IDE SQL multiplataforma (recomendada) |

**Extensões PostgreSQL usadas:**
- `uuid-ossp` — geração de UUIDs
- `pg_trgm` — busca por similaridade (LIKE com índice GIN)
- `tablefunc` — funções de tabela cruzada (CROSSTAB/PIVOT)

---

## Boas Práticas Aplicadas

- **Idempotência**: todos os scripts usam `IF NOT EXISTS` e `ON CONFLICT` — executáveis múltiplas vezes sem erro
- **Documentação no banco**: `COMMENT ON TABLE/COLUMN` em todos os objetos relevantes
- **Nomenclatura consistente**: `snake_case`, prefixos por camada (`raw_`, `stg_`, `dim_`, `fato_`, `vw_`)
- **Constraints nomeadas**: todas as constraints têm nomes descritivos para facilitar manutenção
- **Soft delete**: tabelas de negócio usam `ativo = FALSE` ao invés de `DELETE` físico
- **Auditoria**: tabelas sensíveis têm triggers de auditoria com JSONB
- **Segurança**: exemplos de RLS (Row Level Security) e segregação de roles

---

## Possíveis Melhorias

- [ ] Adicionar exemplos com **MySQL** e **SQL Server** nos módulos DDL e DML
- [ ] Módulo sobre **JSON e JSONB** (dados semi-estruturados)
- [ ] Módulo sobre **full-text search** (busca por texto em português)
- [ ] Módulo sobre **funções geoespaciais** (PostGIS)
- [ ] Exemplos de integração com **Python** (psycopg2, SQLAlchemy)
- [ ] Exemplos de integração com **dbt** (Data Build Tool)
- [ ] Laboratório com **dados reais** (dataset público como ENEM, SIGTAP, etc.)
- [ ] Exercícios com gabarito por módulo
- [ ] Testes de conhecimento (quizzes)

---

## Autor

Desenvolvido para uso em aulas de **SQL para Engenharia de Dados**.

| | |
|---|---|
| **Instrutor** | Walter Gonzaga |
| **LinkedIn** | www.linkedin.com/in/walter-gonzaga |
| **GitHub** |https://github.com/Walterbiel|

---

> "Um bom Engenheiro de Dados não precisa decorar a sintaxe — precisa entender o modelo mental por trás de cada decisão."

---

*Material de uso educacional. Baseado em PostgreSQL 14+.*
