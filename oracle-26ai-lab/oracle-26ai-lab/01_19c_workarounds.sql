-- ============================================================
-- Oracle 19c SQL Workarounds
-- File: 01_19c_workarounds.sql
-- Run on: Oracle 19c (LTS)
-- Prereq: 00_setup.sql
-- ============================================================
-- 19c에서 각 기능을 어떻게 우회해야 했는지 보여줍니다.
-- 26ai에서 실행해도 동작은 하지만, 불필요한 복잡도가 눈에 띕니다.
-- ============================================================

PROMPT ============================================================
PROMPT  Oracle 19c — 7가지 SQL 우회 패턴 모음
PROMPT ============================================================


-- ============================================================
-- FEATURE 01: Boolean Data Type
-- ============================================================
-- 19c에는 SQL용 BOOLEAN 컬럼 타입이 없습니다.
-- NUMBER(1) 또는 CHAR(1)로 대체하고, CHECK 제약을 수동으로 걸어야 합니다.
-- ============================================================

PROMPT
PROMPT [Feature 01] Boolean — NUMBER(1) + CHECK 우회 패턴
PROMPT

-- BOOLEAN 컬럼으로 CREATE 시도 시 ORA-00902 발생
-- CREATE TABLE t (id NUMBER, flag BOOLEAN);  ← ORA-00902: invalid datatype

BEGIN EXECUTE IMMEDIATE 'DROP TABLE product_flags_19c'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- 방법 A: NUMBER(1) + 컬럼마다 CHECK 제약
CREATE TABLE product_flags_19c (
    product_id      NUMBER(6) PRIMARY KEY,
    is_active       NUMBER(1) NOT NULL DEFAULT 1,
    is_featured     NUMBER(1) NOT NULL DEFAULT 0,
    is_discontinued NUMBER(1) NOT NULL DEFAULT 0,
    CONSTRAINT chk_active       CHECK (is_active       IN (0, 1)),
    CONSTRAINT chk_featured     CHECK (is_featured     IN (0, 1)),
    CONSTRAINT chk_discontinued CHECK (is_discontinued IN (0, 1))
    -- 컬럼 추가할 때마다 CHECK도 추가해야 함
);

INSERT INTO product_flags_19c VALUES (101, 1, 1, 0);
INSERT INTO product_flags_19c VALUES (102, 1, 0, 0);
INSERT INTO product_flags_19c VALUES (103, 0, 0, 1);
COMMIT;

-- WHERE에서 숫자 비교 — 의도가 불분명
SELECT product_id
FROM product_flags_19c
WHERE is_active = 1
  AND is_discontinued = 0;

-- WHERE is_active = TRUE 는 ORA-00904 ("TRUE": invalid identifier)
-- SELECT product_id FROM product_flags_19c WHERE is_active = TRUE;

-- 방법 B: CHAR(1) Y/N — 일부 팀이 선호하지만 NUMBER(1)과 혼용되면 혼란
BEGIN EXECUTE IMMEDIATE 'DROP TABLE user_prefs_19c'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
CREATE TABLE user_prefs_19c (
    user_id      NUMBER(6) PRIMARY KEY,
    email_alerts CHAR(1)   NOT NULL DEFAULT 'Y',
    newsletter   CHAR(1)   NOT NULL DEFAULT 'Y',
    CONSTRAINT chk_email CHECK (email_alerts IN ('Y', 'N')),
    CONSTRAINT chk_news  CHECK (newsletter   IN ('Y', 'N'))
);
INSERT INTO user_prefs_19c VALUES (1, 'Y', 'N');
INSERT INTO user_prefs_19c VALUES (2, 'N', 'Y');
COMMIT;

-- 테이블마다 0/1 vs Y/N 혼용 — 개발자가 각 테이블의 컨벤션을 외워야 함
SELECT p.product_id,
       p.is_active     AS active_01,    -- NUMBER: 0 또는 1
       u.email_alerts  AS email_yn      -- CHAR: 'Y' 또는 'N'
FROM product_flags_19c p
JOIN user_prefs_19c u ON u.user_id = p.product_id
WHERE p.is_active = 1          -- 숫자 비교
  AND u.email_alerts = 'Y';   -- 문자 비교 — 혼용

-- PL/SQL BOOLEAN → SQL 컬럼: 수동 변환 필수
DECLARE
    v_flag BOOLEAN := TRUE;
    v_val  NUMBER(1);
BEGIN
    -- v_flag를 SQL 컬럼에 직접 쓸 수 없음 → CASE로 변환
    v_val := CASE WHEN v_flag THEN 1 ELSE 0 END;
    UPDATE product_flags_19c SET is_active = v_val WHERE product_id = 102;
    -- UPDATE ... SET is_active = v_flag 는 ORA-06550: PLS-00382 타입 불일치
    ROLLBACK;
END;
/

-- SUM(is_active) 로 true count를 구하는 패턴 — 의미론적으로 어색
SELECT
    SUM(is_active)                    AS active_count,      -- 1의 합 = active 수
    COUNT(*) - SUM(is_active)         AS inactive_count,
    ROUND(AVG(is_active) * 100, 1)    AS pct_active,
    SUM(is_active * is_featured)      AS active_and_featured -- boolean을 곱셈으로 AND 처리
FROM product_flags_19c;

PROMPT → 컬럼마다 CHECK 제약 필요, 0/1 vs Y/N 혼용, PL/SQL 경계에서 수동 변환


-- ============================================================
-- FEATURE 02: IF EXISTS / IF NOT EXISTS
-- ============================================================
-- 19c에서 DDL은 오브젝트 없으면 DROP이, 이미 있으면 CREATE가 에러를 냅니다.
-- 재실행 가능한 스크립트를 만들려면 모든 DDL을 PL/SQL로 감싸야 합니다.
-- ============================================================

PROMPT
PROMPT [Feature 02] IF EXISTS — PL/SQL 예외 블록 우회 패턴
PROMPT

-- 이미 없는 테이블을 DROP하면: ORA-00942
-- DROP TABLE temp_staging;  ← ORA-00942 발생

-- 오브젝트 타입마다 에러 코드가 다름:
-- -942  = 테이블/뷰 없음
-- -1418 = 인덱스 없음
-- -2289 = 시퀀스 없음
-- -4043 = 프로시저/함수/뷰 없음

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE temp_staging';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -942 THEN NULL;  -- 없으면 무시
        ELSE RAISE;
        END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP INDEX idx_temp_batch';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -1418 THEN NULL;
        ELSE RAISE;
        END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE staging_seq';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -2289 THEN NULL;
        ELSE RAISE;
        END IF;
END;
/

-- CREATE도 안전하게 하려면 USER_TABLES 사전 조회 필요
DECLARE v_c NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'TEMP_STAGING';
    IF v_c = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE temp_staging (
                id        NUMBER PRIMARY KEY,
                batch_id  NUMBER,
                payload   VARCHAR2(500),
                loaded_at TIMESTAMP DEFAULT SYSTIMESTAMP
            )';
    END IF;
END;
/

-- 두 번 실행 → 스킵 확인
DECLARE v_c NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_c FROM user_tables WHERE table_name = 'TEMP_STAGING';
    IF v_c = 0 THEN
        EXECUTE IMMEDIATE 'CREATE TABLE temp_staging (id NUMBER PRIMARY KEY)';
    ELSE
        DBMS_OUTPUT.PUT_LINE('temp_staging: 이미 존재, 스킵');
    END IF;
END;
/

PROMPT → 오브젝트 1개당 PL/SQL 블록 1개. 10개 오브젝트 = 10개 블록 (~70라인)
PROMPT   에러 코드를 오브젝트 타입마다 외워야 함


-- ============================================================
-- FEATURE 03: Table Value Constructors
-- ============================================================
-- 19c에는 VALUES(r1),(r2),(r3) 표준 구문이 없습니다.
-- INSERT ALL + SELECT * FROM DUAL, 또는 UNION ALL + DUAL 패턴을 씁니다.
-- ============================================================

PROMPT
PROMPT [Feature 03] Table Value Constructors — INSERT ALL / UNION ALL FROM DUAL
PROMPT

BEGIN EXECUTE IMMEDIATE 'DROP TABLE regions_19c'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
CREATE TABLE regions_19c (
    region_id   NUMBER(4)    PRIMARY KEY,
    region_name VARCHAR2(50) NOT NULL,
    country     VARCHAR2(50),
    timezone    VARCHAR2(30)
);

-- 방법 1: 행마다 INSERT (N행 = N번 파싱, N번 네트워크 왕복)
INSERT INTO regions_19c VALUES (1, 'North America', 'Canada',        'America/Toronto');
INSERT INTO regions_19c VALUES (2, 'Europe',        'United Kingdom', 'Europe/London');
INSERT INTO regions_19c VALUES (3, 'Asia Pacific',  'Japan',          'Asia/Tokyo');
INSERT INTO regions_19c VALUES (4, 'South America', 'Brazil',         'America/Sao_Paulo');
INSERT INTO regions_19c VALUES (5, 'Middle East',   'UAE',            'Asia/Dubai');
COMMIT;

BEGIN EXECUTE IMMEDIATE 'TRUNCATE TABLE regions_19c'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- 방법 2: INSERT ALL — 마지막에 반드시 SELECT * FROM DUAL 필요 (Oracle 전용)
INSERT ALL
    INTO regions_19c VALUES (1, 'North America', 'Canada',         'America/Toronto')
    INTO regions_19c VALUES (2, 'Europe',        'United Kingdom',  'Europe/London')
    INTO regions_19c VALUES (3, 'Asia Pacific',  'Japan',           'Asia/Tokyo')
    INTO regions_19c VALUES (4, 'South America', 'Brazil',          'America/Sao_Paulo')
    INTO regions_19c VALUES (5, 'Middle East',   'UAE',             'Asia/Dubai')
SELECT * FROM DUAL;  -- ← Oracle 전용 트릭. 표준 SQL 아님.
COMMIT;

-- 방법 3: 인라인 값 테이블이 필요할 때 — UNION ALL + DUAL
-- 할인율을 임시 테이블 없이 조인하는 패턴
SELECT o.order_id, o.region, o.total_amount,
       d.discount_rate,
       ROUND(o.total_amount * (1 - d.discount_rate), 2) AS discounted_total
FROM orders o
JOIN (
    SELECT 'North' AS region, 0.10 AS discount_rate FROM DUAL UNION ALL
    SELECT 'South',            0.05                  FROM DUAL UNION ALL
    SELECT 'East',             0.08                  FROM DUAL UNION ALL
    SELECT 'West',             0.12                  FROM DUAL
) d ON o.region = d.region
ORDER BY o.order_id;

PROMPT → INSERT ALL + SELECT * FROM DUAL: Oracle 전용 구문, 행마다 INTO 반복
PROMPT   UNION ALL FROM DUAL: 행이 많을수록 급격히 장황해짐


-- ============================================================
-- FEATURE 04: UPDATE with JOIN
-- ============================================================
-- 19c에서 UPDATE는 다른 테이블을 직접 JOIN할 수 없습니다.
-- SET에 상관 서브쿼리, WHERE에 EXISTS — 업데이트할 컬럼마다 서브쿼리 1개씩.
-- ============================================================

PROMPT
PROMPT [Feature 04] UPDATE JOIN — 상관 서브쿼리 우회 패턴
PROMPT

BEGIN EXECUTE IMMEDIATE 'DROP TABLE cat_discounts'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
CREATE TABLE cat_discounts (
    cat_id       NUMBER(4) PRIMARY KEY,
    discount_pct NUMBER(5,2) NOT NULL
);
INSERT INTO cat_discounts VALUES (1, 8.0);
INSERT INTO cat_discounts VALUES (2, 5.0);
INSERT INTO cat_discounts VALUES (3, 3.0);
INSERT INTO cat_discounts VALUES (5, 10.0);
COMMIT;

BEGIN EXECUTE IMMEDIATE 'DROP TABLE salary_adjustments'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
CREATE TABLE salary_adjustments (
    emp_id        NUMBER(6) PRIMARY KEY,
    new_salary    NUMBER(10,2),
    new_job_title VARCHAR2(50)
);
INSERT INTO salary_adjustments VALUES (1002, 92000, 'Senior Developer');
INSERT INTO salary_adjustments VALUES (1003, 88000, 'Developer II');
INSERT INTO salary_adjustments VALUES (1007, 75000, 'Senior Sales Rep');
COMMIT;

-- 단일 컬럼 업데이트: SET에 서브쿼리 + WHERE에 EXISTS
UPDATE products p
SET p.unit_price = p.unit_price * (1 - (
        SELECT cd.discount_pct / 100
        FROM cat_discounts cd
        WHERE cd.cat_id = p.cat_id
    ))
WHERE EXISTS (
    SELECT 1 FROM cat_discounts cd WHERE cd.cat_id = p.cat_id
);
ROLLBACK;

-- 2컬럼 업데이트: 같은 테이블에서 가져오는데도 서브쿼리가 2개
UPDATE employees e
SET
    e.salary    = (SELECT sa.new_salary
                   FROM salary_adjustments sa WHERE sa.emp_id = e.emp_id),
    e.job_title = (SELECT sa.new_job_title
                   FROM salary_adjustments sa WHERE sa.emp_id = e.emp_id)
WHERE EXISTS (
    SELECT 1 FROM salary_adjustments sa WHERE sa.emp_id = e.emp_id
);
-- salary_adjustments를 총 3번 접근 (서브쿼리 2 + EXISTS 1)

SELECT emp_id, first_name, job_title, salary
FROM employees WHERE emp_id IN (1002, 1003, 1007);

ROLLBACK;

-- 차선책: MERGE (upsert 목적의 구문을 UPDATE에 오용)
MERGE INTO employees tgt
USING salary_adjustments src
ON (tgt.emp_id = src.emp_id)
WHEN MATCHED THEN
    UPDATE SET tgt.salary = src.new_salary, tgt.job_title = src.new_job_title;
ROLLBACK;

PROMPT → 2컬럼 업데이트 = 서브쿼리 3개. 컬럼 늘수록 서브쿼리도 늘어남.
PROMPT   MERGE가 그나마 낫지만 upsert 문법을 update에 쓰는 건 과도함.


-- ============================================================
-- FEATURE 05: RETURNING OLD/NEW Values
-- ============================================================
-- 19c의 RETURNING INTO는 변경 후(NEW) 값만 반환합니다.
-- 변경 전(OLD) 값을 알려면 DML 전에 SELECT를 별도로 실행해야 합니다.
-- ============================================================

PROMPT
PROMPT [Feature 05] RETURNING — 변경 전 값 캡처를 위한 사전 SELECT 패턴
PROMPT

-- UPDATE 후 NEW 값은 얻을 수 있지만 OLD 값은 이미 사라짐
DECLARE
    v_new_price NUMBER;
BEGIN
    UPDATE products SET unit_price = unit_price * 1.10
    WHERE product_id = 101
    RETURNING unit_price INTO v_new_price;
    DBMS_OUTPUT.PUT_LINE('New price: ' || v_new_price);
    -- OLD price는 알 수 없음 — 이미 덮어씌워짐
    ROLLBACK;
END;
/

-- 감사 로그를 남기려면 3단계 필요
DECLARE
    v_old_price NUMBER;
    v_new_price NUMBER;
BEGIN
    -- 1) 변경 전 조회 (DB 왕복 1회)
    SELECT unit_price INTO v_old_price FROM products WHERE product_id = 101;

    -- 2) 업데이트 + NEW 값 캡처
    UPDATE products SET unit_price = unit_price * 1.10
    WHERE product_id = 101
    RETURNING unit_price INTO v_new_price;

    -- 3) 감사 로그 기록
    INSERT INTO audit_log (table_name, operation, record_id, old_value, new_value)
    VALUES ('products', 'UPDATE', 101,
            'price=' || v_old_price, 'price=' || v_new_price);
    COMMIT;
END;
/

-- DELETE도 마찬가지 — 삭제된 값은 사전 SELECT로만 알 수 있음
DECLARE
    v_status VARCHAR2(20);
    v_amount NUMBER;
BEGIN
    SELECT status, total_amount INTO v_status, v_amount
    FROM orders WHERE order_id = 5004;

    DELETE FROM orders WHERE order_id = 5004;

    INSERT INTO audit_log (table_name, operation, record_id, old_value)
    VALUES ('orders', 'DELETE', 5004,
            'status=' || v_status || ',amount=' || v_amount);
    ROLLBACK;
END;
/

-- MERGE는 RETURNING 자체가 없음 → 사전/사후 SELECT + 존재 여부 체크 필요
DECLARE
    v_old_price NUMBER;
    v_new_price NUMBER;
    v_exists    NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_exists FROM products WHERE product_id = 105;
    IF v_exists > 0 THEN
        SELECT unit_price INTO v_old_price FROM products WHERE product_id = 105;
    END IF;

    MERGE INTO products tgt USING DUAL
    ON (tgt.product_id = 105)
    WHEN MATCHED THEN
        UPDATE SET unit_price = unit_price * 1.05
    WHEN NOT MATCHED THEN
        INSERT (product_id, product_name, cat_id, unit_price, stock_qty, is_active)
        VALUES (105, 'New', 1, 99.99, 10, 1);

    SELECT unit_price INTO v_new_price FROM products WHERE product_id = 105;
    DBMS_OUTPUT.PUT_LINE('old=' || NVL(TO_CHAR(v_old_price),'N/A') || ' new=' || v_new_price);
    ROLLBACK;
END;
/

PROMPT → 감사 로그 1건: SELECT + UPDATE + INSERT = 3 ops
PROMPT   N행 배치: N×SELECT + N×UPDATE = 2N ops
PROMPT   MERGE RETURNING: 불가 (트리거 또는 pre/post SELECT로 대체)


-- ============================================================
-- FEATURE 06: GROUP BY ALL
-- ============================================================
-- 19c는 SELECT의 비집계 컬럼을 GROUP BY에 전부 나열해야 합니다.
-- 하나라도 빠지면 ORA-00979. 리팩토링 시 자주 실수합니다.
-- ============================================================

PROMPT
PROMPT [Feature 06] GROUP BY — 비집계 컬럼 전체 나열 패턴
PROMPT

-- 6개 비집계 컬럼 → GROUP BY에 6개 복붙
SELECT
    d.dept_name,
    d.location,
    e.job_title,
    EXTRACT(YEAR FROM o.order_date)   AS order_year,
    EXTRACT(MONTH FROM o.order_date)  AS order_month,
    o.region,
    COUNT(o.order_id)                 AS order_count,
    SUM(o.total_amount)               AS total_revenue
FROM orders o
JOIN employees e ON o.emp_id = e.emp_id
JOIN departments d ON e.dept_id = d.dept_id
GROUP BY
    d.dept_name,
    d.location,
    e.job_title,
    EXTRACT(YEAR FROM o.order_date),   -- ALIAS 사용 불가 (ORA-00904)
    EXTRACT(MONTH FROM o.order_date),  -- 표현식 그대로 복붙
    o.region
ORDER BY d.dept_name, order_year, order_month;

-- CASE 표현식도 GROUP BY에 그대로 복붙해야 함
SELECT
    c.cat_name,
    p.product_name,
    p.unit_price,
    CASE
        WHEN p.unit_price < 50  THEN 'Budget'
        WHEN p.unit_price < 150 THEN 'Standard'
        ELSE 'Premium'
    END                        AS price_tier,
    COUNT(oi.item_id)          AS times_ordered,
    SUM(oi.quantity)           AS total_sold
FROM products p
JOIN categories c  ON p.cat_id = c.cat_id
LEFT JOIN order_items oi ON p.product_id = oi.product_id
GROUP BY
    c.cat_name,
    p.product_name,
    p.unit_price,
    CASE                        -- SELECT의 CASE를 그대로 반복
        WHEN p.unit_price < 50  THEN 'Budget'
        WHEN p.unit_price < 150 THEN 'Standard'
        ELSE 'Premium'
    END
ORDER BY c.cat_name, total_sold DESC;

-- ORA-00979 재현 (주석 해제 시)
-- SELECT genre, release_year, platform, COUNT(*), SUM(revenue)
-- FROM game_sales
-- GROUP BY genre, release_year;  -- platform 누락 → ORA-00979

PROMPT → SELECT에 컬럼 추가 = GROUP BY도 수정 필요. CASE 중복은 리팩토링 함정.


-- ============================================================
-- FEATURE 07: QUALIFY Clause
-- ============================================================
-- 분석 함수(RANK, ROW_NUMBER 등) 결과를 필터링하려면
-- 같은 레벨의 WHERE에서 alias를 쓸 수 없어 서브쿼리가 필수입니다.
-- ============================================================

PROMPT
PROMPT [Feature 07] Analytic Filter — 서브쿼리/CTE 우회 패턴
PROMPT

-- 장르별 상위 2개 게임: RANK() 결과를 WHERE에서 직접 못 씀
SELECT game_title, genre, units_sold, sales_rank
FROM (
    SELECT
        game_title, genre, units_sold,
        RANK() OVER (PARTITION BY genre ORDER BY units_sold DESC) AS sales_rank
    FROM game_sales
)
WHERE sales_rank <= 2   -- 이 alias는 같은 레벨에서 쓸 수 없어 서브쿼리 필요
ORDER BY genre, sales_rank;

-- AVG() OVER() 결과 필터링 — 서브쿼리 필수
SELECT game_title, genre, price, genre_avg_price, price_diff
FROM (
    SELECT
        game_title, genre, price,
        ROUND(AVG(price) OVER (PARTITION BY genre), 2)              AS genre_avg_price,
        ROUND(price - AVG(price) OVER (PARTITION BY genre), 2)      AS price_diff
    FROM game_sales
)
WHERE price > genre_avg_price
ORDER BY price_diff DESC;

-- 복합 조건: CTE 사용해도 SELECT가 두 레벨
WITH game_ranked AS (
    SELECT
        game_title, genre, revenue, platform,
        ROUND(AVG(revenue) OVER (PARTITION BY genre), 2)              AS genre_avg,
        RANK() OVER (PARTITION BY genre ORDER BY revenue DESC)        AS genre_rank,
        ROUND(revenue / AVG(revenue) OVER (PARTITION BY genre) * 100, 1) AS pct_of_avg
    FROM game_sales
)
SELECT game_title, genre, revenue, genre_avg, genre_rank, pct_of_avg
FROM game_ranked
WHERE revenue > genre_avg
  AND genre_rank <= 3
ORDER BY genre, genre_rank;

-- 부서별 상위 2명 — WHERE(row filter)와 rank filter가 다른 레벨에 있어야 함
SELECT first_name || ' ' || last_name AS name, dept_id, salary, dept_rank
FROM (
    SELECT
        e.first_name, e.last_name, e.dept_id, e.salary,
        RANK() OVER (PARTITION BY e.dept_id ORDER BY e.salary DESC) AS dept_rank
    FROM employees e
    WHERE e.is_active = 1  -- 이 WHERE는 안쪽
)
WHERE dept_rank <= 2       -- 이 WHERE는 바깥쪽 — 두 레벨 관리 필요
ORDER BY dept_id, dept_rank;

PROMPT → 분석 함수 결과 필터 = 최소 서브쿼리 1단계. 조건 복합 시 CTE 추가.

PROMPT
PROMPT ============================================================
PROMPT  19c 7가지 우회 패턴 완료
PROMPT  → 02_26ai_enhancements.sql 로 26ai 방식과 비교하세요
PROMPT ============================================================
