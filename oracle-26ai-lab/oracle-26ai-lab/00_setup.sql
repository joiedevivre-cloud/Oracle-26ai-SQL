
-- ----------------------------------------------------------
BEGIN EXECUTE IMMEDIATE 'DROP TABLE order_items CASCADE CONSTRAINTS';   EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE orders CASCADE CONSTRAINTS';         EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE products CASCADE CONSTRAINTS';       EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE categories CASCADE CONSTRAINTS';     EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE employees CASCADE CONSTRAINTS';      EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE departments CASCADE CONSTRAINTS';    EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE salaries CASCADE CONSTRAINTS';       EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE audit_log CASCADE CONSTRAINTS';      EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE game_sales CASCADE CONSTRAINTS';     EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE order_seq';                       EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ----------------------------------------------------------
-- DEPARTMENTS
-- ----------------------------------------------------------
CREATE TABLE departments (
    dept_id     NUMBER(4)    PRIMARY KEY,
    dept_name   VARCHAR2(50) NOT NULL,
    location    VARCHAR2(50),
    budget      NUMBER(12,2)
);

INSERT INTO departments VALUES (10, 'Engineering',  'Toronto',   5000000);
INSERT INTO departments VALUES (20, 'Marketing',    'Montreal',  2000000);
INSERT INTO departments VALUES (30, 'Sales',        'Vancouver', 3500000);
INSERT INTO departments VALUES (40, 'HR',           'Calgary',   1200000);
INSERT INTO departments VALUES (50, 'Finance',      'Ottawa',    1800000);

-- ----------------------------------------------------------
-- EMPLOYEES
-- ----------------------------------------------------------
CREATE TABLE employees (
    emp_id      NUMBER(6)    PRIMARY KEY,
    first_name  VARCHAR2(50) NOT NULL,
    last_name   VARCHAR2(50) NOT NULL,
    dept_id     NUMBER(4)    REFERENCES departments(dept_id),
    job_title   VARCHAR2(50),
    hire_date   DATE,
    salary      NUMBER(10,2),
    manager_id  NUMBER(6),
    is_active   NUMBER(1)    DEFAULT 1 CHECK (is_active IN (0,1))  -- 19c style boolean
);

INSERT INTO employees VALUES (1001, 'Alice',   'Kim',     10, 'Senior DBA',      DATE '2019-03-15', 110000, NULL, 1);
INSERT INTO employees VALUES (1002, 'Bob',     'Park',    10, 'Developer',       DATE '2020-07-01', 85000,  1001, 1);
INSERT INTO employees VALUES (1003, 'Carol',   'Lee',     10, 'Developer',       DATE '2021-01-10', 82000,  1001, 1);
INSERT INTO employees VALUES (1004, 'David',   'Choi',    20, 'Marketing Lead',  DATE '2018-11-20', 95000,  NULL, 1);
INSERT INTO employees VALUES (1005, 'Eve',     'Jung',    20, 'Analyst',         DATE '2022-04-05', 72000,  1004, 1);
INSERT INTO employees VALUES (1006, 'Frank',   'Oh',      30, 'Sales Manager',   DATE '2017-06-01', 105000, NULL, 1);
INSERT INTO employees VALUES (1007, 'Grace',   'Yoon',    30, 'Sales Rep',       DATE '2020-09-15', 68000,  1006, 1);
INSERT INTO employees VALUES (1008, 'Henry',   'Bae',     30, 'Sales Rep',       DATE '2021-03-22', 68000,  1006, 1);
INSERT INTO employees VALUES (1009, 'Irene',   'Kwon',    40, 'HR Specialist',   DATE '2019-08-01', 74000,  NULL, 1);
INSERT INTO employees VALUES (1010, 'James',   'Shin',    50, 'Controller',      DATE '2016-12-01', 125000, NULL, 1);
INSERT INTO employees VALUES (1011, 'Karen',   'Han',     10, 'Junior Dev',      DATE '2023-02-14', 70000,  1001, 1);
INSERT INTO employees VALUES (1012, 'Leo',     'Jang',    30, 'Sales Rep',       DATE '2022-11-01', 65000,  1006, 0);  -- inactive

-- ----------------------------------------------------------
-- SALARIES (history table)
-- ----------------------------------------------------------
CREATE TABLE salaries (
    sal_id      NUMBER       PRIMARY KEY,
    emp_id      NUMBER(6)    REFERENCES employees(emp_id),
    salary      NUMBER(10,2) NOT NULL,
    effective_date DATE      NOT NULL,
    end_date       DATE
);

INSERT INTO salaries VALUES (1, 1001, 90000,  DATE '2019-03-15', DATE '2021-06-30');
INSERT INTO salaries VALUES (2, 1001, 100000, DATE '2021-07-01', DATE '2023-06-30');
INSERT INTO salaries VALUES (3, 1001, 110000, DATE '2023-07-01', NULL);
INSERT INTO salaries VALUES (4, 1002, 75000,  DATE '2020-07-01', DATE '2022-12-31');
INSERT INTO salaries VALUES (5, 1002, 85000,  DATE '2023-01-01', NULL);
INSERT INTO salaries VALUES (6, 1006, 90000,  DATE '2017-06-01', DATE '2020-05-31');
INSERT INTO salaries VALUES (7, 1006, 105000, DATE '2020-06-01', NULL);
INSERT INTO salaries VALUES (8, 1010, 110000, DATE '2016-12-01', DATE '2022-12-31');
INSERT INTO salaries VALUES (9, 1010, 125000, DATE '2023-01-01', NULL);

-- ----------------------------------------------------------
-- CATEGORIES
-- ----------------------------------------------------------
CREATE TABLE categories (
    cat_id      NUMBER(4)    PRIMARY KEY,
    cat_name    VARCHAR2(50) NOT NULL,
    parent_id   NUMBER(4)
);

INSERT INTO categories VALUES (1, 'Electronics',  NULL);
INSERT INTO categories VALUES (2, 'Computers',    1);
INSERT INTO categories VALUES (3, 'Mobile',       1);
INSERT INTO categories VALUES (4, 'Clothing',     NULL);
INSERT INTO categories VALUES (5, 'Sports',       NULL);
INSERT INTO categories VALUES (6, 'Books',        NULL);

-- ----------------------------------------------------------
-- PRODUCTS
-- ----------------------------------------------------------
CREATE TABLE products (
    product_id   NUMBER(6)     PRIMARY KEY,
    product_name VARCHAR2(100) NOT NULL,
    cat_id       NUMBER(4)     REFERENCES categories(cat_id),
    unit_price   NUMBER(10,2)  NOT NULL,
    stock_qty    NUMBER(8)     DEFAULT 0,
    is_active    NUMBER(1)     DEFAULT 1 CHECK (is_active IN (0,1)),  -- 19c style
    created_date DATE          DEFAULT SYSDATE
);

INSERT INTO products VALUES (101, 'Laptop Pro 15',        2, 1499.99, 50,  1, DATE '2023-01-15');
INSERT INTO products VALUES (102, 'Wireless Mouse',        1, 29.99,  200, 1, DATE '2023-02-01');
INSERT INTO products VALUES (103, 'iPhone 15 Case',        3, 19.99,  500, 1, DATE '2023-03-10');
INSERT INTO products VALUES (104, 'USB-C Hub 7-Port',      2, 79.99,  120, 1, DATE '2023-04-05');
INSERT INTO products VALUES (105, 'Running Shoes X',       5, 129.99, 80,  1, DATE '2023-05-20');
INSERT INTO products VALUES (106, 'Yoga Mat Pro',          5, 49.99,  150, 1, DATE '2023-06-01');
INSERT INTO products VALUES (107, 'SQL Mastery Book',      6, 49.99,  300, 1, DATE '2023-07-15');
INSERT INTO products VALUES (108, 'Bluetooth Speaker',     1, 89.99,  90,  1, DATE '2023-08-01');
INSERT INTO products VALUES (109, 'Monitor 27" 4K',        2, 599.99, 30,  1, DATE '2023-09-10');
INSERT INTO products VALUES (110, 'Winter Parka',          4, 249.99, 60,  1, DATE '2023-10-01');
INSERT INTO products VALUES (111, 'Legacy Keyboard',       1, 39.99,  0,   0, DATE '2022-01-01');  -- discontinued
INSERT INTO products VALUES (112, 'Old USB Hub',           1, 19.99,  0,   0, DATE '2021-06-01');  -- discontinued

-- ----------------------------------------------------------
-- ORDERS
-- ----------------------------------------------------------
CREATE SEQUENCE order_seq START WITH 5001 INCREMENT BY 1 NOCACHE;

CREATE TABLE orders (
    order_id     NUMBER(8)    PRIMARY KEY,
    emp_id       NUMBER(6)    REFERENCES employees(emp_id),  -- salesperson
    order_date   DATE         NOT NULL,
    region       VARCHAR2(30) NOT NULL,
    status       VARCHAR2(20) DEFAULT 'PENDING',
    total_amount NUMBER(12,2) DEFAULT 0
);

INSERT INTO orders VALUES (5001, 1007, DATE '2024-01-10', 'North', 'SHIPPED',   1529.98);
INSERT INTO orders VALUES (5002, 1007, DATE '2024-01-25', 'North', 'DELIVERED', 299.97);
INSERT INTO orders VALUES (5003, 1008, DATE '2024-02-05', 'South', 'SHIPPED',   729.96);
INSERT INTO orders VALUES (5004, 1012, DATE '2024-02-14', 'West',  'CANCELLED', 49.99);
INSERT INTO orders VALUES (5005, 1007, DATE '2024-03-01', 'North', 'DELIVERED', 1699.97);
INSERT INTO orders VALUES (5006, 1008, DATE '2024-03-15', 'East',  'PENDING',   89.99);
INSERT INTO orders VALUES (5007, 1007, DATE '2024-04-02', 'North', 'DELIVERED', 649.97);
INSERT INTO orders VALUES (5008, 1008, DATE '2024-04-20', 'South', 'SHIPPED',   1049.98);

-- ----------------------------------------------------------
-- ORDER_ITEMS
-- ----------------------------------------------------------
CREATE TABLE order_items (
    item_id      NUMBER(8)   PRIMARY KEY,
    order_id     NUMBER(8)   REFERENCES orders(order_id),
    product_id   NUMBER(6)   REFERENCES products(product_id),
    quantity     NUMBER(4)   NOT NULL,
    unit_price   NUMBER(10,2) NOT NULL,
    line_total   NUMBER(12,2) GENERATED ALWAYS AS (quantity * unit_price) VIRTUAL
);

INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (1, 5001, 101, 1, 1499.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (2, 5001, 102, 1,   29.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (3, 5002, 106, 2,   49.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (4, 5002, 103, 5,   19.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (5, 5003, 104, 3,   79.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (6, 5003, 108, 4,   89.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (7, 5004, 106, 1,   49.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (8, 5005, 109, 2,  599.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
    (9, 5005, 107, 1,   49.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
   (10, 5006, 108, 1,   89.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
   (11, 5007, 105, 3,  129.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
   (12, 5007, 103, 4,   19.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
   (13, 5008, 101, 1, 1499.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
   (14, 5008, 102, 1,   29.99);
INSERT INTO order_items (item_id, order_id, product_id, quantity, unit_price) VALUES
   (15, 5008, 104, 1,   79.99);

-- ----------------------------------------------------------
-- AUDIT_LOG
-- ----------------------------------------------------------
CREATE TABLE audit_log (
    log_id       NUMBER       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name   VARCHAR2(50),
    operation    VARCHAR2(10),
    record_id    NUMBER,
    old_value    VARCHAR2(500),
    new_value    VARCHAR2(500),
    changed_by   VARCHAR2(50) DEFAULT USER,
    changed_at   TIMESTAMP    DEFAULT SYSTIMESTAMP
);

-- ----------------------------------------------------------
-- GAME_SALES (for QUALIFY lab)
-- ----------------------------------------------------------
CREATE TABLE game_sales (
    game_id      NUMBER PRIMARY KEY,
    game_title   VARCHAR2(100) NOT NULL,
    genre        VARCHAR2(50)  NOT NULL,
    release_year NUMBER        NOT NULL,
    price        NUMBER(6,2)   NOT NULL,
    units_sold   NUMBER        NOT NULL,
    revenue      NUMBER(12,2)  NOT NULL,
    platform     VARCHAR2(20)  DEFAULT 'Multi'
);

INSERT INTO game_sales VALUES (1,  'Cosmic Raiders',        'Action',    2023, 59.99, 145000,   8698550.00, 'Multi');
INSERT INTO game_sales VALUES (2,  'Fantasy Quest VII',     'RPG',       2023, 69.99, 328000,  22956720.00, 'Multi');
INSERT INTO game_sales VALUES (3,  'Speed Demon Racing',    'Racing',    2024, 49.99,  89000,   4449110.00, 'PC');
INSERT INTO game_sales VALUES (4,  'Mystery Manor',         'Adventure', 2023, 39.99,  76000,   3039240.00, 'Multi');
INSERT INTO game_sales VALUES (5,  'Battle Royale Legends', 'Action',    2024,  0.00, 2500000,        0.00, 'Multi');
INSERT INTO game_sales VALUES (6,  'Puzzle Paradise',       'Puzzle',    2024, 19.99, 156000,   3118440.00, 'Mobile');
INSERT INTO game_sales VALUES (7,  'Dragon Age Chronicles', 'RPG',       2023, 69.99, 445000,  31145550.00, 'Multi');
INSERT INTO game_sales VALUES (8,  'Soccer Star 2024',      'Sports',    2024, 59.99, 234000,  14037660.00, 'Multi');
INSERT INTO game_sales VALUES (9,  'Space Survival',        'Action',    2024, 44.99, 167000,   7513330.00, 'PC');
INSERT INTO game_sales VALUES (10, 'Card Master Pro',       'Puzzle',    2023,  9.99, 423000,   4225770.00, 'Mobile');
INSERT INTO game_sales VALUES (11, 'Medieval Warfare',      'Strategy',  2024, 54.99, 198000,  10888020.00, 'PC');
INSERT INTO game_sales VALUES (12, 'Dungeon Crawlers',      'RPG',       2024, 59.99, 287000,  17217130.00, 'Multi');
INSERT INTO game_sales VALUES (13, 'Street Racers',         'Racing',    2023, 49.99, 134000,   6698660.00, 'Multi');
INSERT INTO game_sales VALUES (14, 'Horror Nights',         'Adventure', 2024, 39.99, 112000,   4478880.00, 'Multi');
INSERT INTO game_sales VALUES (15, 'Tennis Championship',   'Sports',    2024, 39.99,  67000,   2679330.00, 'Multi');
INSERT INTO game_sales VALUES (16, 'Kingdom Builder',       'Strategy',  2023, 49.99, 245000,  12247550.00, 'PC');
INSERT INTO game_sales VALUES (17, 'Ninja Warriors',        'Action',    2023, 59.99, 189000,  11337110.00, 'Multi');
INSERT INTO game_sales VALUES (18, 'Word Wizard',           'Puzzle',    2024, 14.99, 289000,   4332110.00, 'Mobile');
INSERT INTO game_sales VALUES (19, 'Island Explorer',       'Adventure', 2024, 44.99, 156000,   7018440.00, 'Multi');
INSERT INTO game_sales VALUES (20, 'Empire Wars',           'Strategy',  2024, 59.99, 312000,  18716880.00, 'PC');
INSERT INTO game_sales VALUES (21, 'Puzzle Quest',          'Puzzle',    2024, 19.99, 156000,   3118440.00, 'Mobile');  -- tie with #6
INSERT INTO game_sales VALUES (22, 'Race Master',           'Racing',    2023, 49.99, 134000,   6698660.00, 'Multi');  -- tie with #13
INSERT INTO game_sales VALUES (23, 'Galaxy Runner',         'Action',    2024, 54.99,  98000,   5389020.00, 'PC');
INSERT INTO game_sales VALUES (24, 'Final Fantasy XI',      'RPG',       2024, 59.99, 198000,  11877804.00, 'Multi');
INSERT INTO game_sales VALUES (25, 'Bike Rush',             'Racing',    2024, 44.99,  72000,   3239280.00, 'Mobile');

COMMIT;
