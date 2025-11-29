SET search_path TO monitoring_base_table;
ALTER TABLE IF EXISTS NATION DROP CONSTRAINT fk_nation_region;
ALTER TABLE IF EXISTS SUPPLIER DROP CONSTRAINT fk_supplier_nation;
ALTER TABLE IF EXISTS CUSTOMER DROP CONSTRAINT fk_customer_nation;
ALTER TABLE IF EXISTS ORDERS DROP CONSTRAINT fk_orders_customer;
ALTER TABLE IF EXISTS LINEITEM DROP CONSTRAINT fk_lineitem_orders;
ALTER TABLE IF EXISTS PARTSUPP DROP CONSTRAINT fk_partsupp_part;
ALTER TABLE IF EXISTS PARTSUPP DROP CONSTRAINT fk_partsupp_supplier;
ALTER TABLE IF EXISTS LINEITEM DROP CONSTRAINT fk_lineitem_delivery;
ALTER TABLE IF EXISTS LINEITEM DROP CONSTRAINT fk_lineitem_partsuppkey;

DROP SCHEMA IF EXISTS monitoring_base_table CASCADE;
CREATE SCHEMA monitoring_base_table;

DROP EXTENSION IF EXISTS "uuid-ossp" CASCADE;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA monitoring_base_table;

SET search_path TO monitoring_base_table;

-- Sccsid:     @(#)dss.ddl	2.1.8.1
CREATE TABLE NATION (
    N_NATIONKEY INTEGER NOT NULL,
    N_NAME CHAR(25) NOT NULL,
    N_REGIONKEY INTEGER NOT NULL,
    N_COMMENT VARCHAR(152)
);

CREATE TABLE REGION (
    R_REGIONKEY INTEGER NOT NULL,
    R_NAME CHAR(25) NOT NULL,
    R_COMMENT VARCHAR(152)
);

CREATE TABLE PART (
    P_PARTKEY INTEGER NOT NULL,
    P_NAME VARCHAR(55) NOT NULL,
    P_MFGR CHAR(25) NOT NULL,
    P_BRAND CHAR(10) NOT NULL,
    P_TYPE VARCHAR(25) NOT NULL,
    P_SIZE INTEGER NOT NULL,
    P_CONTAINER CHAR(10) NOT NULL,
    P_RETAILPRICE DECIMAL(15, 2) NOT NULL,
    P_COMMENT VARCHAR(23) NOT NULL
);

CREATE TABLE SUPPLIER (
    S_SUPPKEY INTEGER NOT NULL,
    S_NAME CHAR(25) NOT NULL,
    S_ADDRESS VARCHAR(40) NOT NULL,
    S_NATIONKEY INTEGER NOT NULL,
    S_PHONE CHAR(15) NOT NULL,
    S_ACCTBAL DECIMAL(15, 2) NOT NULL,
    S_COMMENT VARCHAR(101) NOT NULL
);

CREATE TABLE PARTSUPP (
    PS_PARTKEY INTEGER NOT NULL,
    PS_SUPPKEY INTEGER NOT NULL,
    PS_AVAILQTY INTEGER NOT NULL,
    PS_SUPPLYCOST DECIMAL(15, 2) NOT NULL,
    PS_COMMENT VARCHAR(199) NOT NULL
);

CREATE TABLE CUSTOMER (
    C_CUSTKEY INTEGER NOT NULL,
    C_NAME VARCHAR(25) NOT NULL,
    C_ADDRESS VARCHAR(40) NOT NULL,
    C_NATIONKEY INTEGER NOT NULL,
    C_PHONE CHAR(15) NOT NULL,
    C_ACCTBAL DECIMAL(15, 2) NOT NULL,
    C_MKTSEGMENT CHAR(10) NOT NULL,
    C_COMMENT VARCHAR(117) NOT NULL
);

CREATE TABLE ORDERS (
    O_ORDERKEY INTEGER NOT NULL,
    O_CUSTKEY INTEGER NOT NULL,
    O_ORDERSTATUS CHAR(1) NOT NULL,
    O_TOTALPRICE DECIMAL(15, 2) NOT NULL,
    O_ORDERDATE DATE NOT NULL,
    O_ORDERPRIORITY CHAR(15) NOT NULL,
    O_CLERK CHAR(15) NOT NULL,
    O_SHIPPRIORITY INTEGER NOT NULL,
    O_COMMENT VARCHAR(79) NOT NULL
);

CREATE TABLE LINEITEM (
    L_ORDERKEY INTEGER NOT NULL,
    L_PARTKEY INTEGER NOT NULL,
    L_SUPPKEY INTEGER NOT NULL,
    L_LINENUMBER INTEGER NOT NULL,
    L_QUANTITY DECIMAL(15, 2) NOT NULL,
    L_EXTENDEDPRICE DECIMAL(15, 2) NOT NULL,
    L_DISCOUNT DECIMAL(15, 2) NOT NULL,
    L_TAX DECIMAL(15, 2) NOT NULL,
    L_RETURNFLAG CHAR(1) NOT NULL,
    L_LINESTATUS CHAR(1) NOT NULL,
    L_SHIPDATE DATE NOT NULL,
    L_COMMITDATE DATE NOT NULL,
    L_RECEIPTDATE DATE NOT NULL,
    L_SHIPINSTRUCT CHAR(25) NOT NULL,
    L_SHIPMODE CHAR(10) NOT NULL,
    L_COMMENT VARCHAR(44) NOT NULL
);
-- Add primary key constraints
ALTER TABLE REGION
ADD CONSTRAINT pk_region PRIMARY KEY (R_REGIONKEY);

ALTER TABLE NATION
ADD CONSTRAINT pk_nation PRIMARY KEY (N_NATIONKEY);

ALTER TABLE SUPPLIER
ADD CONSTRAINT pk_supplier PRIMARY KEY (S_SUPPKEY);

ALTER TABLE CUSTOMER
ADD CONSTRAINT pk_customer PRIMARY KEY (C_CUSTKEY);

ALTER TABLE ORDERS
ADD CONSTRAINT pk_orders PRIMARY KEY (O_ORDERKEY);

ALTER TABLE LINEITEM
ADD CONSTRAINT pk_lineitem UNIQUE (L_ORDERKEY, L_LINENUMBER);

ALTER TABLE PART
ADD CONSTRAINT pk_part PRIMARY KEY (P_PARTKEY);

ALTER TABLE PARTSUPP
ADD CONSTRAINT pk_partsupp UNIQUE (PS_PARTKEY, PS_SUPPKEY);


-- Fill tables with data
COPY region FROM '/ocbc/region.tbl' CSV DELIMITER '|';
COPY nation FROM '/ocbc/nation.tbl' CSV DELIMITER '|';
COPY customer FROM '/ocbc/customer.tbl' CSV DELIMITER '|';
COPY supplier FROM '/ocbc/supplier.tbl' CSV DELIMITER '|';
COPY part FROM '/ocbc/part.tbl' CSV DELIMITER '|';
COPY partsupp FROM '/ocbc/partsupp.tbl' CSV DELIMITER '|';
COPY orders FROM '/ocbc/orders.tbl' CSV DELIMITER '|';
COPY lineitem FROM '/ocbc/lineitem.tbl' CSV DELIMITER '|';

-- Add ids for easier reuse as OCEL ids
 ALTER TABLE
    LINEITEM
 ADD
    COLUMN LI_LINEITEMKEY SERIAL PRIMARY KEY;

ALTER TABLE
    PARTSUPP
ADD COLUMN PS_PARTSUPPKEY SERIAL PRIMARY KEY;

-- Insert data for delivery: for every order insert the customer key
DROP TABLE IF EXISTS DELIVERY;
CREATE TABLE DELIVERY (
    D_DELIVERYKEY SERIAL PRIMARY KEY,
    D_CUSTKEY INTEGER,
    D_DELIVERYDATE DATE,
    D_ORDERKEY INTEGER
);

INSERT INTO
    DELIVERY (D_CUSTKEY, D_DELIVERYDATE, D_ORDERKEY)
SELECT
    o.o_custkey,
    l.L_SHIPDATE,
    o.O_ORDERKEY
FROM
    ORDERS o JOIN LINEITEM l ON o.O_ORDERKEY = l.L_ORDERKEY
GROUP BY
    o.O_ORDERKEY, o.O_CUSTKEY, l.L_SHIPDATE;

-- Enhance LINEITEM with delivery key
ALTER TABLE
    LINEITEM
ADD
    COLUMN L_DELIVERYKEY INTEGER;

UPDATE
    lineitem
SET
    l_deliverykey = d.d_deliverykey
FROM
    delivery d
WHERE
    lineitem.l_orderkey = d.d_orderkey AND lineitem.L_SHIPDATE = d.D_DELIVERYDATE;


-- Adapt LINEITEM to key for PARTSUPP id
-- Add corresponding column to LINEITEM
ALTER TABLE LINEITEM
    ADD COLUMN L_PARTSUPPKEY INTEGER;

-- Populate L_PARTSUPPKEY
UPDATE LINEITEM l
SET L_PARTSUPPKEY = p.PS_PARTSUPPKEY
FROM PARTSUPP p
WHERE l.L_PARTKEY = p.PS_PARTKEY AND l.L_SUPPKEY = p.PS_SUPPKEY;

-- Add foreign key constraint

-- Remove L_PARTKEY and L_SUPPKEY from LINEITEM
-- ALTER TABLE LINEITEM
--    DROP COLUMN L_PARTKEY,
--    DROP COLUMN L_SUPPKEY;

-- Make keys globally unique

UPDATE monitoring_base_table.region
SET r_regionkey = r_regionkey + 10000000;
UPDATE monitoring_base_table.nation
SET n_regionkey = n_regionkey + 10000000;

UPDATE monitoring_base_table.nation
SET n_nationkey = n_nationkey + (SELECT MAX(r_regionkey) FROM monitoring_base_table.region) + 1;
UPDATE monitoring_base_table.customer
SET c_nationkey = c_nationkey + (SELECT MAX(r_regionkey) FROM monitoring_base_table.region) + 1;
UPDATE monitoring_base_table.supplier
SET s_nationkey = s_nationkey + (SELECT MAX(r_regionkey) FROM monitoring_base_table.region) + 1;

UPDATE monitoring_base_table.part
SET p_partkey = p_partkey + (SELECT MAX(n_nationkey) FROM monitoring_base_table.nation) + 1;
UPDATE monitoring_base_table.partsupp
SET ps_partkey = ps_partkey + (SELECT MAX(n_nationkey) FROM monitoring_base_table.nation) + 1;
UPDATE monitoring_base_table.lineitem
SET l_partkey = l_partkey + (SELECT MAX(n_nationkey) FROM monitoring_base_table.nation) + 1;

UPDATE monitoring_base_table.customer
SET c_custkey = c_custkey + (SELECT MAX(p_partkey)  FROM monitoring_base_table.part) + 1;
UPDATE monitoring_base_table.orders
SET o_custkey = o_custkey + (SELECT MAX(p_partkey)  FROM monitoring_base_table.part) + 1;
UPDATE monitoring_base_table.delivery
SET d_custkey = d_custkey + (SELECT MAX(p_partkey)  FROM monitoring_base_table.part) + 1;

UPDATE monitoring_base_table.supplier
SET s_suppkey = s_suppkey + (SELECT MAX(c_custkey) FROM monitoring_base_table.customer) + 1;
UPDATE monitoring_base_table.partsupp
SET ps_suppkey = ps_suppkey + (SELECT MAX(c_custkey) FROM monitoring_base_table.customer) + 1;
UPDATE monitoring_base_table.lineitem
SET l_suppkey = l_suppkey + (SELECT MAX(c_custkey) FROM monitoring_base_table.customer) + 1;

UPDATE monitoring_base_table.orders
SET o_orderkey = o_orderkey + (SELECT MAX(s_suppkey) FROM monitoring_base_table.supplier) + 1;
UPDATE monitoring_base_table.lineitem
SET l_orderkey = l_orderkey + (SELECT MAX(s_suppkey) FROM monitoring_base_table.supplier) + 1;

UPDATE monitoring_base_table.delivery
SET d_deliverykey = d_deliverykey + (SELECT MAX(o_orderkey) FROM monitoring_base_table.orders) + 1;
UPDATE monitoring_base_table.lineitem
SET l_deliverykey = l_deliverykey + (SELECT MAX(o_orderkey) FROM monitoring_base_table.orders) + 1;

UPDATE monitoring_base_table.partsupp
SET PS_PARTSUPPKEY = PS_PARTSUPPKEY + (SELECT MAX(d_deliverykey) FROM monitoring_base_table.delivery) + 1;
UPDATE monitoring_base_table.lineitem
SET l_PARTSUPPKEY = l_PARTSUPPKEY + (SELECT MAX(d_deliverykey) FROM monitoring_base_table.delivery) + 1;

-- Add foreign key constraints with ON UPDATE CASCADE
ALTER TABLE NATION
ADD CONSTRAINT fk_nation_region FOREIGN KEY (N_REGIONKEY) REFERENCES REGION(R_REGIONKEY) ON UPDATE CASCADE;

ALTER TABLE SUPPLIER
ADD CONSTRAINT fk_supplier_nation FOREIGN KEY (S_NATIONKEY) REFERENCES NATION(N_NATIONKEY) ON UPDATE CASCADE;

ALTER TABLE CUSTOMER
ADD CONSTRAINT fk_customer_nation FOREIGN KEY (C_NATIONKEY) REFERENCES NATION(N_NATIONKEY) ON UPDATE CASCADE;

ALTER TABLE ORDERS
ADD CONSTRAINT fk_orders_customer FOREIGN KEY (O_CUSTKEY) REFERENCES CUSTOMER(C_CUSTKEY) ON UPDATE CASCADE;

ALTER TABLE LINEITEM
ADD CONSTRAINT fk_lineitem_orders FOREIGN KEY (L_ORDERKEY) REFERENCES ORDERS(O_ORDERKEY) ON UPDATE CASCADE,
ADD CONSTRAINT fk_lineitem_partsupp FOREIGN KEY (L_PARTKEY, L_SUPPKEY) REFERENCES PARTSUPP(PS_PARTKEY, PS_SUPPKEY) ON UPDATE CASCADE;

ALTER TABLE PARTSUPP
ADD CONSTRAINT fk_partsupp_part FOREIGN KEY (PS_PARTKEY) REFERENCES PART(P_PARTKEY) ON UPDATE CASCADE,
ADD CONSTRAINT fk_partsupp_supplier FOREIGN KEY (PS_SUPPKEY) REFERENCES SUPPLIER(S_SUPPKEY) ON UPDATE CASCADE;

ALTER TABLE LINEITEM
ADD CONSTRAINT fk_lineitem_delivery FOREIGN KEY (L_DELIVERYKEY) REFERENCES DELIVERY(D_DELIVERYKEY) ON UPDATE CASCADE;

ALTER TABLE LINEITEM
    ADD CONSTRAINT fk_lineitem_partsuppkey FOREIGN KEY (L_PARTSUPPKEY) REFERENCES PARTSUPP(PS_PARTSUPPKEY) ON UPDATE CASCADE;


