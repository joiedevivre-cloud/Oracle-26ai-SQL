-- ============================================================
-- Oracle AI Database 26ai SQL Enhancements
-- File: 02_26ai_enhancements.sql
-- Run on: Oracle AI Database 26ai
-- Prereq: 00_setup.sql
-- ============================================================

PROMPT ============================================================
PROMPT  Oracle AI Database 26ai — 7가지 SQL 개선사항
PROMPT ============================================================


-- ============================================================
-- FEATURE 01: Boolean Data Type
-- ============================================================

PROMPT
PROMPT [Feature 01] Boolean — 네이티브 BOOLEAN 타입
PROMPT

BEGIN EXECUTE IMMEDIATE 'DROP TABLE product_flags'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE user_prefs'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE consent_log'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- 26ai: BOOLEAN이 DDL에서 바로 사용 가능. CHECK 제약 불필요.
CREATE TABLE product_flags (
    product_id      NUMBER(6) PRIMARY KEY,
    is_active       BOOLEAN   NOT NULL DEFAULT TRUE,
    is_featured     BOOLEAN   NOT NULL DEFAULT FALSE,
    is_discontinued BOOLEAN   DEFAULT FALSE
);

-- 데이터 딕셔너리에서 BOOLEAN 타입 확인
SELECT column_name, data_type, data_default
FROM user_tab_columns
WHERE table_name = 'PRODUCT_FLAGS'
ORDER BY column_id;

-- INSERT에 TRUE/FALSE 리터럴 사용
INSERT INTO product_flags VALUES (101, TRUE,  TRUE,  FALSE);
INSERT INTO product_flags VALUES (102, TRUE,  FALSE, FALSE);
INSERT INTO product_flags VALUES (103, FALSE, FALSE, TRUE);
INSERT INTO product_flags VALUES (104, TRUE,  TRUE,  FALSE);
COMMIT;

SELECT product_id, is_active, is_featured, is_discontinued
FROM product_flags ORDER BY product_id;

-- WHERE: 두 가지 형태 모두 가능
SELECT product_id FROM product_flags
WHERE is_active = TRUE AND NOT is_discontinued;  -- explicit

SELECT product_id FROM product_flags
WHERE is_active AND is_featured AND NOT is_discontinued;  -- implicit (더 간결)

-- UPDATE: boolean 리터럴 직접 사용
UPDATE product_flags
SET is_discontinued = TRUE,
    is_active       = FALSE
WHERE product_id = 103;

-- CASE WHEN boolean
SELECT
    product_id,
    CASE is_active
        WHEN TRUE  THEN 'Available'
        WHEN FALSE THEN 'Unavailable'
    END AS status,
    CASE
        WHEN is_active AND is_featured AND NOT is_discontinued THEN 'PROMOTE'
        ELSE 'SKIP'
    END AS marketing_action
FROM product_flags
ORDER BY product_id;

-- 집계: COUNT(CASE WHEN boolean ...) — 의미론적으로 명확
SELECT
    COUNT(*)                                    AS total,
    COUNT(CASE WHEN is_active   THEN 1 END)     AS active_count,
    COUNT(CASE WHEN is_featured THEN 1 END)     AS featured_count,
    ROUND(COUNT(CASE WHEN is_active THEN 1 END) * 100.0 / COUNT(*), 1) AS pct_active
FROM product_flags;

-- PL/SQL ↔ SQL BOOLEAN 통합 — 19c에서는 수동 변환 필요했던 부분
DECLARE
    v_flag BOOLEAN;
BEGIN
    SELECT is_active INTO v_flag
    FROM product_flags WHERE product_id = 101;  -- BOOLEAN 컬럼 직접 SELECT INTO

    v_flag := TRUE;
    UPDATE product_flags SET is_active = v_flag  -- BOOLEAN 변수 직접 SET
    WHERE product_id = 104;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('PL/SQL <-> SQL BOOLEAN 변환 없이 동작');
END;
/

-- NULL: 3값 논리 (TRUE / FALSE / NULL)
CREATE TABLE consent_log (
    user_id           NUMBER(6) PRIMARY KEY,
    marketing_consent BOOLEAN,  -- NULL = 미응답
    data_sharing      BOOLEAN
);
INSERT INTO consent_log VALUES (1, TRUE,  TRUE);
INSERT INTO consent_log VALUES (2, FALSE, FALSE);
INSERT INTO consent_log VALUES (3, NULL,  NULL);   -- 아직 응답 안 함
COMMIT;

SELECT user_id,
       CASE marketing_consent
           WHEN TRUE  THEN 'Opted In'
           WHEN FALSE THEN 'Opted Out'
           ELSE 'Pending'
       END AS consent_status
FROM consent_log;

-- RETURNING OLD/NEW과도 연동 (Feature 05 미리보기)
DECLARE
    v_old BOOLEAN;
    v_new BOOLEAN;
BEGIN
    UPDATE product_flags
    SET is_active = NOT is_active  -- toggle
    WHERE product_id = 102
    RETURNING OLD is_active, NEW is_active INTO v_old, v_new;

    DBMS_OUTPUT.PUT_LINE('102 is_active: ' ||
        CASE WHEN v_old THEN 'TRUE' ELSE 'FALSE' END || ' → ' ||
        CASE WHEN v_new THEN 'TRUE' ELSE 'FALSE' END);
    ROLLBACK;
END;
/

PROMPT → BOOLEAN 컬럼: CHECK 제약 불필요, TRUE/FALSE 리터럴, NOT 연산자, PL/SQL 통합


-- ============================================================
-- FEATURE 02: IF EXISTS / IF NOT EXISTS
-- ============================================================

PROMPT
PROMPT [Feature 02] IF EXISTS — 한 줄 DDL로 안전한 오브젝트 관리
PROMPT

-- 없어도 에러 없이 DROP
DROP TABLE IF EXISTS temp_staging;
DROP TABLE IF EXISTS migration_log;
DROP SEQUENCE IF EXISTS staging_seq;
DROP INDEX IF EXISTS idx_temp_batch;
DROP VIEW IF EXISTS v_pending;

-- 이미 있어도 에러 없이 CREATE
CREATE TABLE IF NOT EXISTS temp_staging (
    id          NUMBER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    batch_id    NUMBER       NOT NULL,
    payload     VARCHAR2(500),
    status      VARCHAR2(20) DEFAULT 'PENDING',
    is_processed BOOLEAN     DEFAULT FALSE,
    loaded_at   TIMESTAMP    DEFAULT SYSTIMESTAMP
);

CREATE TABLE IF NOT EXISTS temp_staging (  -- 두 번 실행해도 에러 없음
    id NUMBER PRIMARY KEY, batch_id NUMBER
);

SELECT column_name, data_type FROM user_tab_columns
WHERE table_name = 'TEMP_STAGING' ORDER BY column_id;

CREATE SEQUENCE IF NOT EXISTS staging_seq START WITH 1000 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE IF NOT EXISTS staging_seq START WITH 1000 INCREMENT BY 1;  -- 두 번 → 스킵

CREATE INDEX IF NOT EXISTS idx_staging_batch ON temp_staging(batch_id);
CREATE INDEX IF NOT EXISTS idx_staging_batch ON temp_staging(batch_id);    -- 스킵

CREATE VIEW IF NOT EXISTS v_pending AS
    SELECT id, batch_id, payload FROM temp_staging
    WHERE status = 'PENDING' AND is_processed = FALSE;

-- 멱등성 검증: 마이그레이션 스크립트 전체를 두 번 실행
-- 19c: 8 오브젝트 = ~65라인 PL/SQL. 26ai: 8라인.
DROP TABLE IF EXISTS migration_log CASCADE CONSTRAINTS;
DROP TABLE IF EXISTS migration_config CASCADE CONSTRAINTS;
DROP SEQUENCE IF EXISTS migration_seq;
DROP INDEX IF EXISTS idx_migration_ver;
DROP VIEW IF EXISTS v_migration_status;

CREATE TABLE IF NOT EXISTS migration_log (
    log_id     NUMBER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    version    VARCHAR2(20) NOT NULL,
    applied_at TIMESTAMP    DEFAULT SYSTIMESTAMP,
    status     VARCHAR2(20) DEFAULT 'APPLIED'
);
CREATE TABLE IF NOT EXISTS migration_config (
    config_key   VARCHAR2(100) PRIMARY KEY,
    config_value VARCHAR2(500)
);
CREATE SEQUENCE IF NOT EXISTS migration_seq START WITH 1 NOCACHE;
CREATE INDEX IF NOT EXISTS idx_migration_ver ON migration_log(version);
CREATE VIEW IF NOT EXISTS v_migration_status AS
    SELECT version, MAX(applied_at) AS last_applied, COUNT(*) AS run_count
    FROM migration_log GROUP BY version;

INSERT INTO migration_log (version, status) VALUES ('26.1.0', 'APPLIED');
COMMIT;

PROMPT → 오브젝트당 한 줄. 재실행 가능. ORA-00942/00955 발생 없음.


-- ============================================================
-- FEATURE 03: Table Value Constructors
-- ============================================================

PROMPT
PROMPT [Feature 03] Table Value Constructors — 멀티로우 INSERT / 인라인 테이블
PROMPT

DROP TABLE IF EXISTS regions CASCADE CONSTRAINTS;
DROP TABLE IF EXISTS holiday_schedule CASCADE CONSTRAINTS;

CREATE TABLE IF NOT EXISTS regions (
    region_id   NUMBER(4)    PRIMARY KEY,
    region_name VARCHAR2(50) NOT NULL,
    country     VARCHAR2(50),
    timezone    VARCHAR2(30)
);
CREATE TABLE IF NOT EXISTS holiday_schedule (
    holiday_id   NUMBER PRIMARY KEY,
    holiday_name VARCHAR2(100),
    holiday_date DATE,
    region_id    NUMBER(4)
);

-- 멀티로우 INSERT — 파싱 1회, 실행 1회
INSERT INTO regions VALUES
    (1, 'North America', 'Canada',         'America/Toronto'),
    (2, 'Europe',        'United Kingdom',  'Europe/London'),
    (3, 'Asia Pacific',  'Japan',           'Asia/Tokyo'),
    (4, 'South America', 'Brazil',          'America/Sao_Paulo'),
    (5, 'Middle East',   'UAE',             'Asia/Dubai');
COMMIT;

-- 12행 한 번에
INSERT INTO holiday_schedule VALUES
    (101, 'New Year',     DATE '2024-01-01', 1),
    (102, 'Family Day',   DATE '2024-02-19', 1),
    (103, 'Canada Day',   DATE '2024-07-01', 1),
    (104, 'New Year',     DATE '2024-01-01', 2),
    (105, 'Easter Mon',   DATE '2024-04-01', 2),
    (106, 'Christmas',    DATE '2024-12-25', 2),
    (107, 'New Year',     DATE '2024-01-01', 3),
    (108, 'Showa Day',    DATE '2024-04-29', 3),
    (109, 'Golden Week',  DATE '2024-05-03', 3),
    (110, 'New Year',     DATE '2024-01-01', 4),
    (111, 'Carnival',     DATE '2024-02-12', 4),
    (112, 'Labour Day',   DATE '2024-05-01', 4);
COMMIT;

-- FROM (VALUES ...) — 인라인 테이블, DUAL 불필요
SELECT o.order_id, o.region, o.total_amount,
       d.discount_rate,
       ROUND(o.total_amount * (1 - d.discount_rate), 2) AS discounted_total
FROM orders o
JOIN (VALUES
    ('North', 0.10),
    ('South', 0.05),
    ('East',  0.08),
    ('West',  0.12)
) d (region, discount_rate) ON o.region = d.region
ORDER BY o.order_id;

-- 인라인 캘린더 — 물리 테이블 없이 분기 기준 JOIN
SELECT f.quarter_name,
       COUNT(o.order_id)           AS order_count,
       SUM(o.total_amount)         AS total_revenue
FROM (VALUES
    (1, 'Q1', DATE '2024-01-01', DATE '2024-03-31'),
    (2, 'Q2', DATE '2024-04-01', DATE '2024-06-30'),
    (3, 'Q3', DATE '2024-07-01', DATE '2024-09-30'),
    (4, 'Q4', DATE '2024-10-01', DATE '2024-12-31')
) f (quarter_num, quarter_name, start_date, end_date)
LEFT JOIN orders o ON o.order_date BETWEEN f.start_date AND f.end_date
GROUP BY f.quarter_num, f.quarter_name
ORDER BY f.quarter_num;

-- MERGE 소스로도 사용 (스테이징 테이블 불필요)
MERGE INTO regions tgt
USING (VALUES
    (3, 'Asia Pacific',  'South Korea', 'Asia/Seoul'),
    (6, 'Africa',        'South Africa', 'Africa/Johannesburg'),
    (7, 'Central Asia',  'Kazakhstan',   'Asia/Almaty')
) src (region_id, region_name, country, timezone)
ON (tgt.region_id = src.region_id)
WHEN MATCHED THEN
    UPDATE SET tgt.country = src.country, tgt.timezone = src.timezone
WHEN NOT MATCHED THEN
    INSERT (region_id, region_name, country, timezone)
    VALUES (src.region_id, src.region_name, src.country, src.timezone);
COMMIT;

SELECT * FROM regions ORDER BY region_id;

PROMPT → INSERT N행 = 1문장. FROM (VALUES ...) 으로 DUAL/UNION ALL 패턴 대체.


-- ============================================================
-- FEATURE 04: Direct Joins in UPDATE
-- ============================================================

PROMPT
PROMPT [Feature 04] UPDATE JOIN — FROM 절 직접 JOIN
PROMPT

DROP TABLE IF EXISTS cat_discounts;
DROP TABLE IF EXISTS salary_adjustments;

CREATE TABLE cat_discounts (cat_id NUMBER(4) PRIMARY KEY, discount_pct NUMBER(5,2) NOT NULL);
INSERT INTO cat_discounts VALUES (1, 8.0);
INSERT INTO cat_discounts VALUES (2, 5.0);
INSERT INTO cat_discounts VALUES (3, 3.0);
INSERT INTO cat_discounts VALUES (5, 10.0);

CREATE TABLE salary_adjustments (
    emp_id NUMBER(6) PRIMARY KEY, new_salary NUMBER(10,2), new_job_title VARCHAR2(50)
);
INSERT INTO salary_adjustments VALUES (1002, 92000, 'Senior Developer');
INSERT INTO salary_adjustments VALUES (1003, 88000, 'Developer II');
INSERT INTO salary_adjustments VALUES (1007, 75000, 'Senior Sales Rep');
COMMIT;

-- 단일 컬럼: FROM JOIN 한 줄
SELECT p.product_id, p.product_name, p.unit_price FROM products WHERE cat_id IN (1,2,3,5);

UPDATE products p
SET p.unit_price = ROUND(p.unit_price * (1 - cd.discount_pct / 100), 2)
FROM cat_discounts cd
WHERE p.cat_id = cd.cat_id;

SELECT p.product_id, p.product_name, p.unit_price FROM products WHERE cat_id IN (1,2,3,5);
ROLLBACK;

-- 2컬럼: 같은 JOIN 한 번으로 처리 (19c: 서브쿼리 3개)
SELECT emp_id, first_name, job_title, salary FROM employees WHERE emp_id IN (1002,1003,1007);

UPDATE employees e
SET e.salary    = sa.new_salary,
    e.job_title = sa.new_job_title
FROM salary_adjustments sa
WHERE e.emp_id = sa.emp_id;

SELECT emp_id, first_name, job_title, salary FROM employees WHERE emp_id IN (1002,1003,1007);
ROLLBACK;

-- FROM에 집계 서브쿼리도 사용 가능
UPDATE products p
SET p.stock_qty = p.stock_qty - sold.total_sold
FROM (
    SELECT oi.product_id, SUM(oi.quantity) AS total_sold
    FROM order_items oi
    JOIN orders o ON oi.order_id = o.order_id
    WHERE o.status IN ('DELIVERED', 'SHIPPED')
    GROUP BY oi.product_id
) sold
WHERE p.product_id = sold.product_id;

SELECT product_id, product_name, stock_qty FROM products ORDER BY product_id;
ROLLBACK;

PROMPT → UPDATE + FROM JOIN: SQL Server/PostgreSQL 문법과 동일.
PROMPT   2컬럼 업데이트 = 서브쿼리 3개 → JOIN 1개.


-- ============================================================
-- FEATURE 05: RETURNING OLD / NEW Values
-- ============================================================

PROMPT
PROMPT [Feature 05] RETURNING OLD/NEW — 단일 DML로 변경 전후 값 캡처
PROMPT

-- UPDATE: OLD, NEW 동시 캡처 (19c: 사전 SELECT 필요)
DECLARE
    v_old NUMBER;
    v_new NUMBER;
BEGIN
    UPDATE products SET unit_price = unit_price * 1.10
    WHERE product_id = 101
    RETURNING OLD unit_price, NEW unit_price INTO v_old, v_new;

    DBMS_OUTPUT.PUT_LINE('price: $' || v_old || ' → $' || v_new ||
                         ' (+' || ROUND((v_new/v_old - 1)*100, 1) || '%)');

    INSERT INTO audit_log (table_name, operation, record_id, old_value, new_value)
    VALUES ('products', 'UPDATE', 101, 'price='||v_old, 'price='||v_new);
    COMMIT;
END;
/
SELECT * FROM audit_log ORDER BY log_id DESC FETCH FIRST 1 ROWS ONLY;

-- 복수 컬럼: OLD/NEW 각각
DECLARE
    v_old_p NUMBER; v_new_p NUMBER;
    v_old_s NUMBER; v_new_s NUMBER;
BEGIN
    UPDATE products
    SET unit_price = 34.99, stock_qty = 180
    WHERE product_id = 102
    RETURNING OLD unit_price, NEW unit_price,
              OLD stock_qty,  NEW stock_qty
    INTO v_old_p, v_new_p, v_old_s, v_new_s;

    DBMS_OUTPUT.PUT_LINE('price: ' || v_old_p || '→' || v_new_p);
    DBMS_OUTPUT.PUT_LINE('stock: ' || v_old_s || '→' || v_new_s);
    ROLLBACK;
END;
/

-- DELETE: 삭제된 값 캡처 (19c: 삭제 전 SELECT 필요)
DECLARE
    v_status VARCHAR2(20);
    v_amount NUMBER;
    v_region VARCHAR2(30);
BEGIN
    DELETE FROM orders WHERE order_id = 5004
    RETURNING OLD status, OLD total_amount, OLD region
    INTO v_status, v_amount, v_region;

    DBMS_OUTPUT.PUT_LINE('Deleted: status=' || v_status ||
                         ' amount=' || v_amount || ' region=' || v_region);

    INSERT INTO audit_log (table_name, operation, record_id, old_value)
    VALUES ('orders', 'DELETE', 5004,
            'status=' || v_status || ',amount=' || v_amount);
    COMMIT;
END;
/

-- BULK COLLECT + OLD/NEW (19c: N×SELECT + N×UPDATE = 2N ops)
DECLARE
    TYPE t_ids IS TABLE OF NUMBER;
    TYPE t_num IS TABLE OF NUMBER;
    v_ids   t_ids;
    v_old_p t_num;
    v_new_p t_num;
    v_input SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST(103, 104, 106, 107, 108);
BEGIN
    UPDATE products
    SET unit_price = ROUND(unit_price * 1.05, 2)
    WHERE product_id IN (SELECT COLUMN_VALUE FROM TABLE(v_input))
    RETURNING OLD product_id, OLD unit_price, NEW unit_price
    BULK COLLECT INTO v_ids, v_old_p, v_new_p;

    FOR i IN 1..v_ids.COUNT LOOP
        DBMS_OUTPUT.PUT_LINE(
            'product ' || v_ids(i) || ': $' || v_old_p(i) || ' → $' || v_new_p(i));
    END LOOP;
    ROLLBACK;
END;
/

-- MERGE RETURNING (19c: 지원 안 됨)
DECLARE
    v_op  VARCHAR2(10);
    v_old NUMBER;
    v_new NUMBER;
BEGIN
    MERGE INTO products tgt
    USING (VALUES (109, 'Monitor 27"', 2, 579.99, 35),
                  (113, 'Smart Watch', 3, 299.99, 25)
    ) src (product_id, product_name, cat_id, unit_price, stock_qty)
    ON (tgt.product_id = src.product_id)
    WHEN MATCHED THEN
        UPDATE SET tgt.unit_price = src.unit_price
    WHEN NOT MATCHED THEN
        INSERT (product_id, product_name, cat_id, unit_price, stock_qty, is_active)
        VALUES (src.product_id, src.product_name, src.cat_id, src.unit_price, src.stock_qty, 1)
    RETURNING
        CASE WHEN OLD product_id IS NULL THEN 'INSERT' ELSE 'UPDATE' END,
        OLD unit_price, NEW unit_price
    INTO v_op, v_old, v_new;

    DBMS_OUTPUT.PUT_LINE('MERGE: ' || v_op ||
        ' old=' || NVL(TO_CHAR(v_old), 'N/A') || ' new=' || v_new);
    ROLLBACK;
END;
/

PROMPT → UPDATE+감사: 3 ops → 2 ops. 배치 N행: 2N → N ops. MERGE RETURNING 신규 지원.


-- ============================================================
-- FEATURE 06: GROUP BY ALL
-- ============================================================

PROMPT
PROMPT [Feature 06] GROUP BY ALL — 비집계 컬럼 자동 그룹핑
PROMPT

-- 6개 비집계 컬럼 → GROUP BY ALL 한 단어로
SELECT
    d.dept_name, d.location, e.job_title,
    EXTRACT(YEAR FROM o.order_date)   AS order_year,
    EXTRACT(MONTH FROM o.order_date)  AS order_month,
    o.region,
    COUNT(o.order_id)                 AS order_count,
    SUM(o.total_amount)               AS total_revenue
FROM orders o
JOIN employees e ON o.emp_id = e.emp_id
JOIN departments d ON e.dept_id = d.dept_id
GROUP BY ALL
ORDER BY d.dept_name, order_year, order_month;

-- CASE 표현식도 자동 감지 (19c: CASE 전체 복붙 필요)
SELECT
    c.cat_name, p.product_name, p.unit_price,
    CASE
        WHEN p.unit_price < 50  THEN 'Budget'
        WHEN p.unit_price < 150 THEN 'Standard'
        ELSE 'Premium'
    END                    AS price_tier,
    COUNT(oi.item_id)      AS times_ordered,
    SUM(oi.quantity)       AS total_sold
FROM products p
JOIN categories c ON p.cat_id = c.cat_id
LEFT JOIN order_items oi ON p.product_id = oi.product_id
GROUP BY ALL
ORDER BY c.cat_name, total_sold DESC NULLS LAST;

-- SELECT에 컬럼 추가해도 GROUP BY 수정 불필요 (리팩토링 안전)
SELECT genre, release_year,
       COUNT(*) AS cnt, SUM(revenue) AS rev
FROM game_sales GROUP BY ALL ORDER BY genre, release_year;

SELECT genre, release_year, platform,  -- 컬럼 추가
       CASE WHEN price = 0 THEN 'F2P' ELSE 'Paid' END AS model,
       COUNT(*) AS cnt, SUM(revenue) AS rev
FROM game_sales GROUP BY ALL ORDER BY genre, release_year;  -- GROUP BY ALL 그대로

-- MINUS로 동등성 검증
SELECT genre, platform, release_year, COUNT(*) cnt, SUM(revenue) rev
FROM game_sales GROUP BY ALL
MINUS
SELECT genre, platform, release_year, COUNT(*) cnt, SUM(revenue) rev
FROM game_sales GROUP BY genre, platform, release_year;
-- 0행 = 결과 동일

-- ROLLUP/CUBE는 여전히 명시적 컬럼 필요 (GROUP BY ALL 대상 아님)
SELECT genre, release_year, COUNT(*), SUM(revenue)
FROM game_sales
GROUP BY ROLLUP(genre, release_year)
ORDER BY genre NULLS LAST, release_year NULLS LAST;

PROMPT → GROUP BY ALL: ORA-00979 없음. CASE 중복 없음. SELECT 변경 시 GROUP BY 불변.


-- ============================================================
-- FEATURE 07: QUALIFY Clause
-- ============================================================

PROMPT
PROMPT [Feature 07] QUALIFY — 분석 함수 결과 인라인 필터
PROMPT
PROMPT 실행 순서: FROM→WHERE→GROUP BY→HAVING→[분석함수]→QUALIFY→ORDER BY
PROMPT

-- RANK(): 장르별 상위 2개 (19c: 서브쿼리 필요)
SELECT game_title, genre, units_sold,
       RANK() OVER (PARTITION BY genre ORDER BY units_sold DESC) AS sales_rank
FROM game_sales
QUALIFY sales_rank <= 2
ORDER BY genre, sales_rank;

-- ROW_NUMBER(): 타이 없이 정확히 N개
SELECT game_title, genre, revenue, platform,
       ROW_NUMBER() OVER (PARTITION BY genre ORDER BY revenue DESC) AS row_num
FROM game_sales
QUALIFY row_num <= 3
ORDER BY genre, row_num;

-- WHERE(사전 필터) + QUALIFY(사후 필터)
SELECT game_title, genre, price, revenue,
       RANK() OVER (PARTITION BY genre ORDER BY revenue DESC) AS genre_rank
FROM game_sales
WHERE price > 0           -- 분석 전: 무료 게임 제외
QUALIFY genre_rank <= 2   -- 분석 후: 장르별 상위 2개
ORDER BY genre, genre_rank;

-- AVG() OVER() alias 직접 참조 (19c: 서브쿼리 필수)
SELECT game_title, genre, price,
       ROUND(AVG(price) OVER (PARTITION BY genre), 2)              AS genre_avg,
       ROUND(price - AVG(price) OVER (PARTITION BY genre), 2)      AS price_diff
FROM game_sales
QUALIFY price > genre_avg    -- alias 참조 — 같은 레벨에서 가능
ORDER BY price_diff DESC;

-- AND 조건 복합
SELECT game_title, genre, revenue,
       ROUND(AVG(revenue) OVER (PARTITION BY genre), 2)              AS genre_avg,
       RANK() OVER (PARTITION BY genre ORDER BY revenue DESC)        AS genre_rank,
       ROUND(revenue / AVG(revenue) OVER (PARTITION BY genre) * 100, 1) AS pct_of_avg
FROM game_sales
QUALIFY revenue > genre_avg
    AND genre_rank <= 3
ORDER BY genre, genre_rank;

-- DENSE_RANK: gap 없는 순위
SELECT game_title, genre, revenue,
       RANK()       OVER (PARTITION BY genre ORDER BY revenue DESC) AS rnk,
       DENSE_RANK() OVER (PARTITION BY genre ORDER BY revenue DESC) AS dense_rnk
FROM game_sales
WHERE genre IN ('Puzzle', 'Racing')
QUALIFY dense_rnk <= 2
ORDER BY genre, dense_rnk, game_title;

-- SUM() OVER(): 장르 매출 집중도
SELECT game_title, genre, revenue,
       ROUND(revenue / SUM(revenue) OVER (PARTITION BY genre) * 100, 1) AS pct_of_genre
FROM game_sales
QUALIFY pct_of_genre > 30
ORDER BY pct_of_genre DESC;

-- NTILE: 가격 대비 판매량 효율 분석 (고볼륨 저매출 = 저가 의심)
SELECT game_title, genre, price, units_sold, revenue,
       NTILE(4) OVER (ORDER BY units_sold DESC) AS vol_quartile,
       NTILE(4) OVER (ORDER BY revenue DESC)    AS rev_quartile
FROM game_sales WHERE price > 0
QUALIFY vol_quartile = 1    -- 판매량 상위 25%
    AND rev_quartile >= 3   -- 매출 하위 50%
ORDER BY units_sold DESC;

-- GROUP BY + HAVING + QUALIFY 한 쿼리에
SELECT genre, release_year,
       COUNT(*)      AS game_count,
       SUM(revenue)  AS total_revenue,
       RANK() OVER (PARTITION BY genre ORDER BY SUM(revenue) DESC) AS yr_rank
FROM game_sales
GROUP BY genre, release_year
HAVING COUNT(*) >= 2    -- 집계 필터
QUALIFY yr_rank = 1     -- 분석 필터
ORDER BY total_revenue DESC;

-- 부서별 상위 2명 (employees 테이블)
SELECT e.first_name || ' ' || e.last_name AS name,
       d.dept_name, e.job_title, e.salary,
       RANK() OVER (PARTITION BY e.dept_id ORDER BY e.salary DESC) AS dept_rank,
       ROUND(e.salary / AVG(e.salary) OVER (PARTITION BY e.dept_id) * 100, 1) AS pct_of_avg
FROM employees e
JOIN departments d ON e.dept_id = d.dept_id
WHERE e.is_active = 1   -- WHERE: 비활성 제외 (분석 전)
QUALIFY dept_rank <= 2  -- QUALIFY: 부서별 상위 2명 (분석 후)
ORDER BY d.dept_name, dept_rank;

-- 19c vs 26ai 동등성 확인
SELECT game_title, genre, revenue, genre_avg, genre_rank, pct_of_avg
FROM (
    SELECT game_title, genre, revenue,
           ROUND(AVG(revenue) OVER (PARTITION BY genre), 2)               AS genre_avg,
           RANK() OVER (PARTITION BY genre ORDER BY revenue DESC)         AS genre_rank,
           ROUND(revenue / AVG(revenue) OVER (PARTITION BY genre) * 100, 1) AS pct_of_avg
    FROM game_sales
)
WHERE revenue > genre_avg AND genre_rank <= 3
ORDER BY genre, genre_rank;
-- 위와 아래 결과가 동일해야 함 ↓
SELECT game_title, genre, revenue,
       ROUND(AVG(revenue) OVER (PARTITION BY genre), 2)               AS genre_avg,
       RANK() OVER (PARTITION BY genre ORDER BY revenue DESC)         AS genre_rank,
       ROUND(revenue / AVG(revenue) OVER (PARTITION BY genre) * 100, 1) AS pct_of_avg
FROM game_sales
QUALIFY revenue > genre_avg AND genre_rank <= 3
ORDER BY genre, genre_rank;

PROMPT → QUALIFY: 서브쿼리 제거, alias 직접 참조, WHERE/HAVING/GROUP BY 동시 사용 가능

PROMPT
PROMPT ============================================================
PROMPT  Oracle AI Database 26ai — 7가지 기능 완료
PROMPT ============================================================
