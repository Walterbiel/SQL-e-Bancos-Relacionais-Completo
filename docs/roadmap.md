# Roadmap de Aprendizado — SQL para Engenharia de Dados

Guia de progressão para dominar SQL no contexto de Engenharia de Dados.

---

## Nível 1 — Fundamentos (Semanas 1-2)

**Objetivo:** Conseguir consultar, inserir e modificar dados com segurança.

### Semana 1

| Dia | Tópico | Arquivo |
|-----|--------|---------|
| 1 | Configurar ambiente + tipos de dados | `database/00_setup.sql` |
| 2 | CREATE TABLE + constraints | `01-fundamentos/01-ddl/01_create_tables.sql` |
| 3 | INSERT + UPSERT | `01-fundamentos/02-dml/01_insert.sql` |
| 4 | SELECT básico + WHERE | `01-fundamentos/03-dql/01_select_basico.sql` |
| 5 | UPDATE + DELETE seguros | `01-fundamentos/02-dml/02_update.sql` + `03_delete.sql` |

### Semana 2

| Dia | Tópico | Arquivo |
|-----|--------|---------|
| 1 | JOINs (INNER, LEFT, RIGHT) | `01-fundamentos/03-dql/03_joins.sql` |
| 2 | GROUP BY, HAVING, agregações | `01-fundamentos/03-dql/02_filtros_where.sql` |
| 3 | Subqueries | `01-fundamentos/03-dql/05_subqueries.sql` |
| 4 | Transações (ACID) | `01-fundamentos/05-tcl/01_transactions.sql` |
| 5 | ALTER TABLE + evolução de schema | `01-fundamentos/01-ddl/02_alter_tables.sql` |

**Checkpoint:** Consegue escrever queries com JOIN, GROUP BY, subqueries e sabe usar transações.

---

## Nível 2 — Intermediário (Semanas 3-4)

**Objetivo:** Modelar dados corretamente e usar objetos avançados do banco.

### Semana 3

| Dia | Tópico | Arquivo |
|-----|--------|---------|
| 1 | Normalização (1FN, 2FN, 3FN) | `02-modelagem/01_normalizacao.sql` |
| 2 | Views e Materialized Views | `03-objetos-avancados/01_views.sql` |
| 3 | Functions e Procedures | `03-objetos-avancados/02_stored_procedures.sql` |
| 4 | Triggers | `03-objetos-avancados/04_triggers.sql` |
| 5 | DCL — controle de acesso | `01-fundamentos/04-dcl/01_grant_revoke.sql` |

### Semana 4

| Dia | Tópico | Arquivo |
|-----|--------|---------|
| 1 | Índices B-tree e compostos | `04-performance/01_indices.sql` |
| 2 | EXPLAIN ANALYZE | `04-performance/02_explain_analyze.sql` |
| 3 | CTEs (WITH) | `05-sql-avancado/01_ctes.sql` |
| 4 | MERGE e UPSERT avançado | `01-fundamentos/02-dml/04_merge.sql` |
| 5 | Boas práticas e anti-patterns | `08-boas-praticas/01_naming_conventions.sql` |

**Checkpoint:** Cria views, functions, triggers e consegue ler o EXPLAIN ANALYZE.

---

## Nível 3 — Avançado (Semanas 5-6)

**Objetivo:** Construir pipelines de dados e estruturas de Data Warehouse.

### Semana 5

| Dia | Tópico | Arquivo |
|-----|--------|---------|
| 1 | Window Functions (ROW_NUMBER, RANK) | `05-sql-avancado/02_window_functions.sql` |
| 2 | Window Functions (LAG, LEAD, média móvel) | `05-sql-avancado/02_window_functions.sql` |
| 3 | Particionamento | `04-performance/03_particionamento.sql` |
| 4 | Modelagem dimensional (Star Schema) | `02-modelagem/02_modelo_dimensional.sql` |
| 5 | SCD Tipo 1 e Tipo 2 | `07-data-warehouse/03_scd_tipo1_tipo2.sql` |

### Semana 6

| Dia | Tópico | Arquivo |
|-----|--------|---------|
| 1-3 | Pipeline ETL completo | `06-etl-com-sql/04_pipeline_completo.sql` |
| 4 | Índices avançados (GIN, BRIN, parcial) | `04-performance/01_indices.sql` (segunda metade) |
| 5 | Revisão + projeto integrador | — |

**Checkpoint:** Implementa um pipeline ETL completo com log, validação e carga no DW.

---

## Projeto Integrador (Final)

Implemente um pipeline completo para um domínio de sua escolha:

1. Modelagem: crie as tabelas OLTP normalizadas
2. DW: crie Star Schema com dimensões e tabela fato
3. ETL: implemente a carga RAW → STAGING → DW
4. Performance: analise e indexe as queries mais lentas
5. Documentação: comente todos os scripts

**Sugestões de domínios:**
- Loja de música (artistas, álbuns, vendas)
- Sistema hospitalar (pacientes, consultas, exames)
- Rede de lojas (filiais, estoque, vendas)
- Dados públicos (ENEM, IPCA, SIGTAP)

---

## Recursos Complementares

### Documentação oficial
- [PostgreSQL Docs](https://www.postgresql.org/docs/current/)
- [PostgreSQL Tutorial](https://www.postgresqltutorial.com/)

### Para aprofundar
- **Livro:** "The Data Warehouse Toolkit" — Ralph Kimball
- **Livro:** "SQL Antipatterns" — Bill Karwin
- **Livro:** "Designing Data-Intensive Applications" — Martin Kleppmann

### Ferramentas
- [pgAdmin 4](https://www.pgadmin.org/) — Interface gráfica
- [DBeaver](https://dbeaver.io/) — IDE SQL multiplataforma
- [explain.dalibo.com](https://explain.dalibo.com/) — Visualizador de EXPLAIN
- [dbdiagram.io](https://dbdiagram.io/) — Diagrama ER online

---

*Roadmap desenvolvido para o curso SQL para Engenharia de Dados.*
