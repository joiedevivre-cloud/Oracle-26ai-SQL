# Oracle 19c vs Oracle AI Database 26ai — SQL Enhancements

Hands-on comparison of 7 SQL enhancements introduced in Oracle AI Database 26ai,
tested against Oracle 19c Enterprise Edition (19.3.0.0.0).

**Test environment:**
- Oracle 19c: Enterprise Edition 19.3.0.0.0 (on-premises, confirmed via `SELECT * FROM v$version`)
- Oracle 26ai: Autonomous Database (Always Free), ca-montreal-1, Oracle Database Actions SQL

---

## Files

| File | Description |
|------|-------------|
| `00_setup.sql` | Common test tables and seed data — run this first |
| `01_19c_workarounds.sql` | All 7 features: how they had to be done in 19c |
| `02_26ai_enhancements.sql` | All 7 features: native 26ai syntax |

```sql
@00_setup.sql
@01_19c_workarounds.sql   -- on Oracle 19c
@02_26ai_enhancements.sql -- on Oracle 26ai ADB
```

---

## Feature 01: Boolean Data Type

**19c behavior (confirmed):**

On Oracle 19c, attempting `CREATE TABLE t (is_active BOOLEAN)` raises:
```
ORA-00902: invalid datatype
```
Using `TRUE` or `FALSE` literals in INSERT raises:
```
ORA-00984: column not allowed here
```
The standard workaround was `NUMBER(1)` with an explicit `CHECK (col IN (0,1))` constraint per column.
Results display as `0` and `1` — no semantic clarity.

**26ai behavior (confirmed):**

`BOOLEAN` is a valid DDL column type. `TRUE` / `FALSE` work natively in INSERT, UPDATE, and WHERE.
The `SELECT` result displays `true` / `false` instead of `0` / `1`.

```sql
CREATE TABLE product_flags (
    product_id      NUMBER(6) PRIMARY KEY,
    is_active       BOOLEAN   NOT NULL DEFAULT TRUE,
    is_featured     BOOLEAN   NOT NULL DEFAULT FALSE,
    is_discontinued BOOLEAN   DEFAULT FALSE
);

INSERT INTO product_flags VALUES (101, TRUE, TRUE, FALSE);

SELECT product_id FROM product_flags
WHERE is_active AND NOT is_discontinued;
```

Note: `BOOLEAN DEFAULT TRUE` raised `ORA-03076` in one test run on ADB — syntax may require
`DEFAULT TRUE` to be placed without inline comment depending on client. The column itself
and all DML operations work correctly once the table is created.

**What changed:**
- No more `CHECK (col IN (0,1))` per column
- `TRUE` / `FALSE` literals in all DML
- PL/SQL `BOOLEAN` and SQL `BOOLEAN` are now the same type — no manual conversion

---

## Feature 02: IF [NOT] EXISTS in DDL

**19c behavior (confirmed):**

Plain `DROP TABLE` on a non-existent table raises `ORA-00942`.
Every safe-drop required a PL/SQL exception block with the correct error code per object type:
- `-942` for tables/views
- `-1418` for indexes
- `-2289` for sequences
- `-4043` for procedures/functions

**26ai behavior (confirmed):**

`DROP TABLE IF EXISTS` and `CREATE TABLE IF NOT EXISTS` work natively, silently skipping
when the object is already present or already absent.

```sql
DROP TABLE IF EXISTS migration_log CASCADE CONSTRAINTS;
DROP SEQUENCE IF EXISTS migration_seq;

CREATE TABLE IF NOT EXISTS migration_log (
    log_id     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    version    VARCHAR2(20) NOT NULL,
    applied_at TIMESTAMP DEFAULT SYSTIMESTAMP
);
CREATE SEQUENCE IF NOT EXISTS migration_seq START WITH 1 NOCACHE;
CREATE INDEX IF NOT EXISTS idx_migration_ver ON migration_log(version);
CREATE VIEW IF NOT EXISTS v_migration_status AS
    SELECT version, MAX(applied_at) AS last_applied, COUNT(*) AS runs
    FROM migration_log GROUP BY version;
```

Running the same script twice produces no errors — fully idempotent.

**What changed:**
- One line per object instead of one PL/SQL block per object
- No need to memorize ORA error codes by object type
- Safe for CI/CD pipelines — scripts can be re-run freely

---

## Feature 03: Table Value Constructors

**19c behavior (confirmed):**

On Oracle 19c, inserting 5 rows into `regions_19c` required 5 separate `INSERT INTO` statements,
each producing `1 row created` — 5 round trips, 5 parse operations.

The `INSERT ALL ... SELECT * FROM DUAL` workaround reduced round trips but required
repeating `INTO tablename VALUES` for every row, and the trailing `SELECT * FROM DUAL`
is Oracle-specific syntax with no ANSI equivalent.

**26ai behavior (confirmed):**

12 rows inserted in a single `INSERT INTO ... VALUES (r1),(r2),...` statement.
Result confirmed in Oracle Database Actions — all rows visible after one execution.

```sql
INSERT INTO regions VALUES
    (1, 'North America', 'Canada',        'America/Toronto'),
    (2, 'Europe',        'United Kingdom', 'Europe/London'),
    (3, 'Asia Pacific',  'Japan',          'Asia/Tokyo');

-- Inline value table in FROM — no UNION ALL FROM DUAL needed
SELECT o.order_id, o.total_amount,
       ROUND(o.total_amount * (1 - d.rate), 2) AS discounted
FROM orders o
JOIN (VALUES ('North', 0.10), ('South', 0.05), ('East', 0.08)) d(region, rate)
  ON o.region = d.region;
```

**What changed:**
- Multi-row INSERT in one statement — one parse, one execute
- `FROM (VALUES ...)` replaces `UNION ALL FROM DUAL` inline table patterns
- Works as MERGE source, subquery filter, or inline JOIN target

---

## Feature 04: Direct Joins in UPDATE

**19c behavior (confirmed):**

`UPDATE products p SET ... FROM cat_discounts cd WHERE p.cat_id = cd.cat_id` raised:
```
ORA-00933: SQL command not properly ended
```
Confirmed on Oracle 19c EE 19.3.0.0.0. Same error for `UPDATE employees` with `FROM salary_adjustments`.

The only working approach was correlated subqueries — one per updated column, plus an `EXISTS` check:
```sql
UPDATE employees e
SET e.salary    = (SELECT sa.new_salary    FROM salary_adjustments sa WHERE sa.emp_id = e.emp_id),
    e.job_title = (SELECT sa.new_job_title FROM salary_adjustments sa WHERE sa.emp_id = e.emp_id)
WHERE EXISTS (SELECT 1 FROM salary_adjustments sa WHERE sa.emp_id = e.emp_id);
```
For 2 columns: 3 subquery executions against the same table.

**26ai behavior (confirmed):**

```sql
UPDATE products p
SET p.unit_price = ROUND(p.unit_price * (1 - cd.discount_pct / 100), 2)
FROM cat_discounts cd
WHERE p.cat_id = cd.cat_id;
```
Result: 3 rows updated — executed successfully on ADB 26ai.

**What changed:**
- `UPDATE ... FROM join_table WHERE key = key` — same syntax as SQL Server / PostgreSQL
- 2-column update: was 3 subqueries, now 1 join condition
- Optimizer can choose hash join or nested loop instead of forced row-by-row FILTER plan

---

## Feature 05: RETURNING OLD / NEW Values

**19c behavior (confirmed):**

`RETURNING unit_price INTO v_new` after UPDATE only captures the post-change value.
The pre-change value is already overwritten — to audit it, a `SELECT` must happen before the DML.
`MERGE` has no `RETURNING` clause at all in 19c.

The workaround for audit logging requires 3 separate operations:
1. `SELECT unit_price INTO v_old ...` — pre-read round trip
2. `UPDATE ... RETURNING unit_price INTO v_new` — DML
3. `INSERT INTO audit_log ...` — log write

**26ai behavior (confirmed):**

```sql
UPDATE products
SET unit_price = 34.99, stock_qty = 180
WHERE product_id = 102
RETURNING OLD unit_price, NEW unit_price,
          OLD stock_qty,  NEW stock_qty
INTO v_old_price, v_new_price, v_old_stock, v_new_stock;
```
Output confirmed: `price: 100 -> 34.99` and `stock: 50 -> 180` — both old and new values
captured in a single DML statement, no pre-SELECT needed.

`MERGE ... RETURNING OLD/NEW` also confirmed working on ADB 26ai.

**What changed:**
- `RETURNING OLD col, NEW col` captures both values in one statement
- DELETE supports `RETURNING OLD` to capture deleted row data
- MERGE now supports RETURNING (impossible in 19c)
- For N-row batch: was 2N operations (SELECT + DML per row), now N operations

---

## Feature 06: GROUP BY ALL

**19c behavior (confirmed):**

`GROUP BY ALL` on Oracle 19c raised:
```
ORA-00936: missing expression
```
Every non-aggregate column in SELECT had to be listed explicitly in GROUP BY.
Missing any one column raises `ORA-00979: not a GROUP BY expression`.
CASE expressions must be duplicated verbatim — changing SELECT requires updating GROUP BY too.

**26ai behavior (confirmed):**

```sql
SELECT
    d.dept_name, d.location, e.job_title,
    EXTRACT(YEAR FROM o.order_date)  AS order_year,
    EXTRACT(MONTH FROM o.order_date) AS order_month,
    o.region,
    COUNT(o.order_id) AS order_count,
    SUM(o.total_amount) AS total_revenue
FROM orders o
JOIN employees e ON o.emp_id = e.emp_id
JOIN departments d ON e.dept_id = d.dept_id
GROUP BY ALL
ORDER BY d.dept_name, order_year, order_month;
```
Executed successfully on ADB 26ai — 6 non-aggregate columns automatically grouped.
`MINUS` comparison against explicit `GROUP BY` confirmed identical results.

**What changed:**
- `GROUP BY ALL` replaces listing every non-aggregate column
- CASE expressions and date functions auto-detected
- Adding or removing a SELECT column no longer requires touching GROUP BY
- ROLLUP / CUBE / GROUPING SETS still require explicit column lists

---

## Feature 07: QUALIFY Clause

**19c behavior (confirmed):**

Filtering analytic function results in 19c always requires a subquery — the alias
`sales_rank` cannot be referenced in the same-level `WHERE` clause:

```sql
SELECT game_title, genre, units_sold, sales_rank
FROM (
    SELECT game_title, genre, units_sold,
           RANK() OVER (PARTITION BY genre ORDER BY units_sold DESC) AS sales_rank
    FROM game_sales
)
WHERE sales_rank <= 2
ORDER BY genre, sales_rank;
```

**26ai behavior (confirmed):**

```sql
SELECT game_title, genre, units_sold,
       RANK() OVER (PARTITION BY genre ORDER BY units_sold DESC) AS sales_rank
FROM game_sales
QUALIFY sales_rank <= 2
ORDER BY genre, sales_rank;
```
Produced identical results in ADB 26ai. Both queries confirmed side-by-side in
Oracle Database Actions — same rows, same order.

`WHERE` (pre-analytic row filter) and `QUALIFY` (post-analytic result filter) can coexist:
```sql
SELECT game_title, genre, revenue,
       RANK() OVER (PARTITION BY genre ORDER BY revenue DESC) AS genre_rank
FROM game_sales
WHERE price > 0          -- excludes free-to-play before ranking
QUALIFY genre_rank <= 2  -- filters rank result after window function runs
ORDER BY genre, genre_rank;
```

`GROUP BY` + `HAVING` + window function + `QUALIFY` all work together in one query.

Evaluation order: `FROM → WHERE → GROUP BY → HAVING → [window functions] → QUALIFY → ORDER BY`

**What changed:**
- Analytic result filtering without a subquery or CTE
- Column aliases from SELECT are directly referenceable in QUALIFY
- Reduces two-level queries to one level

---

## Error Reference

Errors confirmed during Oracle 19c EE 19.3.0.0.0 testing:

| Error | Trigger | Feature |
|-------|---------|---------|
| `ORA-00902: invalid datatype` | `CREATE TABLE t (flag BOOLEAN)` | Boolean |
| `ORA-00984: column not allowed here` | `INSERT INTO t VALUES (TRUE, FALSE)` | Boolean |
| `ORA-00942: table or view does not exist` | `DROP TABLE non_existent_table` | IF EXISTS |
| `ORA-00933: SQL command not properly ended` | `UPDATE t SET col = v FROM other_table` | UPDATE JOIN |
| `ORA-00936: missing expression` | `GROUP BY ALL` | GROUP BY ALL |

All confirmed working on Oracle Autonomous Database 26ai, ca-montreal-1.
