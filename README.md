# Oracle 19c vs 26ai — SQL Enhancements

Oracle AI Database 26ai에서 새로 추가된 SQL 기능들을 19c 방식과 직접 비교한 테스트 케이스입니다.  
Oracle Autonomous Database 26ai (Always Free, ca-montreal-1) 에서 직접 실행하며 검증했습니다.

## 파일 구성

| 파일 | 설명 |
|------|------|
| `00_setup.sql` | 공통 테스트 데이터 (먼저 실행) |
| `01_19c_workarounds.sql` | 7개 기능의 19c 방식 — 에러 확인, 우회법 |
| `02_26ai_enhancements.sql` | 7개 기능의 26ai 네이티브 구문 |

## 실행 순서

```sql
@00_setup.sql
@01_19c_workarounds.sql   -- Oracle 19c에서
@02_26ai_enhancements.sql -- Oracle 26ai ADB에서
```

## 다루는 기능

| # | 기능 | 19c 방식 | 26ai |
|---|------|----------|------|
| 01 | Boolean Data Type | `NUMBER(1)` + CHECK / `CHAR(1)` Y/N | `BOOLEAN`, `TRUE`/`FALSE` 리터럴 |
| 02 | IF EXISTS | PL/SQL `BEGIN EXECUTE IMMEDIATE ... EXCEPTION` | `DROP TABLE IF EXISTS` |
| 03 | Table Value Constructors | `INSERT ALL` / `UNION ALL FROM DUAL` | `VALUES (r1),(r2),(r3)` |
| 04 | UPDATE with JOIN | 상관 서브쿼리 (컬럼당 1개) | `UPDATE ... FROM JOIN` |
| 05 | RETURNING OLD/NEW | DML 전 SELECT 필수 | `RETURNING OLD col, NEW col` |
| 06 | GROUP BY ALL | 비집계 컬럼 전부 나열 필수, ORA-00979 | `GROUP BY ALL` |
| 07 | QUALIFY | 서브쿼리/CTE 필수 | `QUALIFY rank <= 2` 인라인 필터 |

## 테스트 환경

- Oracle Autonomous Database 26ai (Always Free Tier)
- Region: ca-montreal-1
- Client: SQLcl 24.x
