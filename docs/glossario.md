# Glossário — SQL para Engenharia de Dados

Referência rápida dos principais termos usados no curso.

---

## A

**ACID** — Propriedades que garantem confiabilidade de transações: Atomicidade, Consistência, Isolamento, Durabilidade.

**Agregação** — Operação que calcula um valor a partir de um conjunto de linhas (COUNT, SUM, AVG, MIN, MAX).

**Alias** — Nome alternativo para uma tabela ou coluna, definido com `AS`.

**Anti-join** — Retorna linhas da tabela A que não têm correspondência em B. Implementado com `LEFT JOIN ... WHERE B.id IS NULL` ou `NOT EXISTS`.

**ANALYZE** — Comando que atualiza as estatísticas do banco usadas pelo query planner.

---

## B

**B-tree** — Estrutura de dados em árvore balanceada usada no tipo padrão de índice. Suporta =, <, >, BETWEEN, ORDER BY.

**Batch** — Lote de registros processados de uma vez. Usado em cargas massivas para controlar o tamanho das transações.

**BCNF** — Boyce-Codd Normal Form. Versão mais rigorosa da 3FN.

**BRIN** — Block Range Index. Índice muito pequeno para colunas que crescem de forma ordenada (ex: timestamps de inserção).

---

## C

**CTE (Common Table Expression)** — Consulta nomeada temporária definida com `WITH`. Melhora legibilidade e permite recursividade.

**Cardinality** — Número de valores distintos em uma coluna. Alta cardinalidade = muitos valores únicos (ex: email). Baixa cardinalidade = poucos valores (ex: boolean, UF).

**Cascade** — Ação que se propaga para registros dependentes. Em FK: `ON DELETE CASCADE` exclui filhos quando o pai é excluído.

**Clustered index** — No PostgreSQL, não existe clustered index nativo. Use `CLUSTER` para reorganizar fisicamente uma tabela na ordem de um índice.

**Constraint** — Regra de integridade aplicada a uma coluna ou tabela. Tipos: PRIMARY KEY, UNIQUE, NOT NULL, CHECK, FOREIGN KEY.

**Covering index** — Índice que contém todas as colunas necessárias para satisfazer uma query (index-only scan).

---

## D

**DDL (Data Definition Language)** — Comandos que definem a estrutura do banco: CREATE, ALTER, DROP, TRUNCATE.

**DCL (Data Control Language)** — Comandos de controle de acesso: GRANT, REVOKE.

**DML (Data Manipulation Language)** — Comandos que manipulam dados: INSERT, UPDATE, DELETE, MERGE.

**DQL (Data Query Language)** — Comandos de consulta: SELECT.

**Data Warehouse (DW)** — Repositório centralizado de dados históricos, otimizado para análise (OLAP).

**Deadlock** — Situação onde duas transações se bloqueiam mutuamente, impedindo qualquer uma de avançar.

**Delta load** — Carga incremental: apenas registros novos ou modificados desde a última carga.

**Dense Rank** — Ranking que não pula números em caso de empate (1, 2, 2, 3, 4...).

**Desnormalização** — Processo intencional de introduzir redundância para melhorar performance de leitura (usado em DW).

**Dimensão** — Tabela que descreve o contexto de um evento (quem, quando, onde, o quê). Ex: dim_clientes, dim_tempo.

---

## E

**ETL** — Extract, Transform, Load. Processo de extração de dados de sistemas fonte, transformação e carga em um repositório destino.

**ELT** — Extract, Load, Transform. Variação moderna onde a transformação ocorre no destino (ex: dbt + cloud DW).

**EXPLAIN** — Comando que mostra o plano de execução de uma query sem executá-la.

**EXPLAIN ANALYZE** — Executa a query e mostra o plano com métricas reais de tempo e linhas.

---

## F

**Fato (Tabela Fato)** — Tabela central do Star Schema que armazena métricas e eventos de negócio. Ex: fato_vendas.

**Foreign Key (FK)** — Constraint que garante que o valor de uma coluna existe na tabela referenciada.

**Full-text search** — Busca em texto livre usando índice GIN e vetores tsvector.

**Full Table Scan** — Também chamado de Sequential Scan (Seq Scan). Lê todas as linhas da tabela. Evite em tabelas grandes com filtros.

---

## G

**GIN** — Generalized Inverted Index. Tipo de índice para arrays, JSONB e full-text search.

**GROUP BY** — Cláusula que agrupa linhas e permite funções de agregação.

---

## H

**HAVING** — Filtra grupos após o GROUP BY (o WHERE filtra antes do agrupamento).

**Hash Join** — Algoritmo de join que constrói uma hash table de uma tabela e a usa para juntar com a outra.

---

## I

**Idempotência** — Propriedade de uma operação que pode ser executada múltiplas vezes com o mesmo resultado. Fundamental em pipelines ETL.

**Índice** — Estrutura auxiliar que acelera buscas. Trade-off: mais rápido no SELECT, mais lento no INSERT/UPDATE/DELETE.

**Index-only scan** — O banco satisfaz a query apenas com o índice, sem acessar a tabela. Muito eficiente.

---

## J

**JSONB** — Tipo de dado do PostgreSQL que armazena JSON em formato binário. Suporta índices GIN e operadores de containment.

**JOIN** — Operação que combina linhas de duas ou mais tabelas baseado em uma condição.

---

## L

**LAG** — Window function que acessa o valor de N linhas anteriores na partição.

**LATERAL** — Permite que uma subquery no FROM referencie colunas de tabelas anteriores no mesmo FROM.

**LEAD** — Window function que acessa o valor de N linhas posteriores na partição.

**LGPD** — Lei Geral de Proteção de Dados (Brasil). Impacta como armazenamos e anonimizamos dados pessoais.

---

## M

**Materialização** — Armazenamento físico do resultado de uma query (Materialized View). Os dados ficam "congelados" até o próximo REFRESH.

**MERGE** — Comando que combina INSERT + UPDATE + DELETE em uma única instrução. Ideal para sincronização de tabelas.

---

## N

**Natural Key (NK)** — Chave de negócio: existe no sistema de origem (CPF, SKU, CNPJ).

**Normalização** — Processo de organizar tabelas para eliminar redundância e garantir integridade.

**NULL** — Valor desconhecido ou ausente. Diferente de zero ou string vazia. Requer `IS NULL` (não `= NULL`).

---

## O

**OLTP** — Online Transaction Processing. Sistemas transacionais do dia a dia (e-commerce, ERP). Muitas escritas pequenas.

**OLAP** — Online Analytical Processing. Sistemas de análise. Poucas escritas grandes, muitas leituras complexas.

---

## P

**Partition pruning** — Otimização automática que elimina partições irrelevantes com base nos filtros da query.

**PL/pgSQL** — Linguagem procedural do PostgreSQL para escrever functions e procedures.

**Primary Key (PK)** — Constraint que garante unicidade e não-nulidade de uma coluna (ou combinação de colunas).

---

## R

**RANK** — Window function de ranking com empates que pula números (1, 2, 2, 4...).

**RLS (Row Level Security)** — Segurança em nível de linha: cada usuário vê apenas as linhas às quais tem acesso.

**ROW_NUMBER** — Window function que atribui número único a cada linha dentro da partição, sem empates.

---

## S

**SCD (Slowly Changing Dimension)** — Dimensão que muda lentamente ao longo do tempo. Tipos: 0, 1, 2, 3, 4, 6.

**Schema** — Namespace lógico dentro do banco de dados. Organiza objetos em grupos (raw, staging, dw).

**Seq Scan** — Sequential Scan: lê todas as linhas da tabela. Normal em tabelas pequenas ou quando retorna >15% das linhas.

**Soft delete** — Marcar registro como inativo (`ativo = FALSE`) ao invés de deletar fisicamente.

**Star Schema** — Modelo dimensional com tabela fato central e dimensões ao redor (formato de estrela).

**Surrogate Key (SK)** — Chave artificial gerada pelo DW (SERIAL, BIGSERIAL, UUID). Independente do sistema de origem.

---

## T

**TCL (Transaction Control Language)** — Comandos de controle de transação: BEGIN, COMMIT, ROLLBACK, SAVEPOINT.

**Transação** — Conjunto de operações que formam uma unidade lógica (ACID). Todas ocorrem ou nenhuma ocorre.

**Trigger** — Código que executa automaticamente quando um evento ocorre (INSERT, UPDATE, DELETE).

**TRUNCATE** — Remove todos os dados de uma tabela. Muito mais rápido que DELETE sem WHERE.

---

## U

**UPSERT** — Update or Insert. Inserção com tratamento de conflito: `INSERT ... ON CONFLICT DO UPDATE`.

---

## V

**VACUUM** — Processo que libera espaço de registros mortos (após DELETE/UPDATE) e atualiza estatísticas.

**View** — Consulta SQL salva com um nome. Tabela virtual que não armazena dados (diferente de Materialized View).

---

## W

**WAL (Write-Ahead Log)** — Log de todas as mudanças no banco antes de aplicá-las. Garante durabilidade e permite replicação.

**Window Function** — Função que calcula valores sobre um conjunto de linhas relacionadas sem colapsar as linhas (ROW_NUMBER, LAG, SUM OVER, etc.).

**work_mem** — Parâmetro do PostgreSQL que define a memória disponível para cada operação de sort/hash. Aumentar melhora performance de queries pesadas.

---

*Glossário em constante atualização. Contribuições são bem-vindas!*
