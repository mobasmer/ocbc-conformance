DROP SCHEMA IF EXISTS cm_ocel_1gb CASCADE;
CREATE SCHEMA cm_ocel_1gb;

DROP EXTENSION IF EXISTS "uuid-ossp" CASCADE;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA cm_ocel_1gb;

SET search_path TO cm_ocel_1gb;

-- Sccsid:     @(#)dss.ddl	2.1.8.1
CREATE TABLE NATION (
    N_NATIONKEY INTEGER PRIMARY KEY,
    N_NAME CHAR(25) NOT NULL,
    N_REGIONKEY INTEGER NOT NULL,
    N_COMMENT VARCHAR(152)
);

CREATE TABLE REGION (
    R_REGIONKEY INTEGER PRIMARY KEY,
    R_NAME CHAR(25) NOT NULL,
    R_COMMENT VARCHAR(152)
);

CREATE TABLE PART (
    P_PARTKEY INTEGER PRIMARY KEY,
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
    S_SUPPKEY INTEGER PRIMARY KEY,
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
    PS_COMMENT VARCHAR(199) NOT NULL,
    PS_PARTSUPPKEY INTEGER PRIMARY KEY,
    UNIQUE (PS_PARTKEY, PS_SUPPKEY)
);

CREATE TABLE CUSTOMER (
    C_CUSTKEY INTEGER PRIMARY KEY,
    C_NAME VARCHAR(25) NOT NULL,
    C_ADDRESS VARCHAR(40) NOT NULL,
    C_NATIONKEY INTEGER NOT NULL,
    C_PHONE CHAR(15) NOT NULL,
    C_ACCTBAL DECIMAL(15, 2) NOT NULL,
    C_MKTSEGMENT CHAR(10) NOT NULL,
    C_COMMENT VARCHAR(117) NOT NULL
);

CREATE TABLE ORDERS (
    O_ORDERKEY INTEGER PRIMARY KEY,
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
    L_COMMENT VARCHAR(44) NOT NULL,
    LI_LINEITEMKEY INTEGER PRIMARY KEY,
    D_DELIVERYKEY INTEGER,
    L_PARTSUPPKEY INTEGER NOT NULL,
    UNIQUE (L_ORDERKEY, L_LINENUMBER)
);

CREATE TABLE DELIVERY (
    D_DELIVERYKEY INTEGER PRIMARY KEY,
    C_CUSTKEY INTEGER
);

--===-- FILL SCHEMA --==--
--- Prepare OCEL tables in destination db
CREATE TABLE object_map_type (
    ocel_type VARCHAR(50) NOT NULL,
    ocel_type_map VARCHAR(50) NOT NULL,
    PRIMARY KEY (ocel_type)
);

INSERT INTO object_map_type (ocel_type, ocel_type_map)
VALUES
    ('ORDER', 'Orders'),
    ('LINEITEM', 'Line Item'),
    ('CUSTOMER', 'Customer'),
    ('PART', 'Part'),
    ('DELIVERY', 'Delivery'),
    ('SUPPLIER', 'Supplier'),
    ('PARTSUPP', 'Part Supplier'),
    ('NATION', 'Nation'),
    ('REGION', 'Region');

CREATE TABLE OBJECT (
    ocel_id INTEGER PRIMARY KEY,
    object_type VARCHAR(50),
    FOREIGN KEY (object_type) REFERENCES object_map_type(ocel_type)
);

CREATE TABLE OBJECT_OBJECT (
    source_object_id INTEGER,
    target_object_id INTEGER,
    qualifier VARCHAR(50),
    PRIMARY KEY (
        source_object_id,
        target_object_id,
        qualifier
    ),
    CONSTRAINT fk_object_source FOREIGN KEY (source_object_id) REFERENCES OBJECT (ocel_id),
    CONSTRAINT fk_object_target FOREIGN KEY (target_object_id) REFERENCES OBJECT (ocel_id)
);

-- Fill OBJECT table with objects from the base tables
INSERT INTO OBJECT (ocel_id, object_type)
SELECT C_CUSTKEY, 'CUSTOMER' FROM monitoring_base_table.CUSTOMER;

INSERT INTO OBJECT (ocel_id, object_type)
SELECT S_SUPPKEY, 'SUPPLIER' FROM monitoring_base_table.SUPPLIER;

INSERT INTO OBJECT (ocel_id, object_type)
SELECT P_PARTKEY, 'PART' FROM monitoring_base_table.PART;

INSERT INTO OBJECT (ocel_id, object_type)
SELECT PS_PARTSUPPKEY, 'PARTSUPP' FROM monitoring_base_table.PARTSUPP;

INSERT INTO OBJECT (ocel_id, object_type)
SELECT N_NATIONKEY, 'NATION' FROM monitoring_base_table.NATION;

INSERT INTO OBJECT (ocel_id, object_type)
SELECT R_REGIONKEY, 'REGION' FROM monitoring_base_table.REGION;

--==-- Copy data from base tables to OCEL tables --==--
INSERT INTO NATION
SELECT * FROM monitoring_base_table.NATION;

INSERT INTO REGION
SELECT * FROM monitoring_base_table.REGION;

INSERT INTO PART
SELECT * FROM monitoring_base_table.PART;

INSERT INTO SUPPLIER
SELECT * FROM monitoring_base_table.SUPPLIER;

INSERT INTO PARTSUPP
SELECT * FROM monitoring_base_table.PARTSUPP;

INSERT INTO CUSTOMER
SELECT * FROM monitoring_base_table.CUSTOMER;

-- Todo: also add links between customer and nation, supplier and nation, etc. as object_object links?
-- Add FKs after object table is filled with data
-- Add missing PKs and FKs
ALTER TABLE
    CUSTOMER
ADD
    CONSTRAINT fk_object_customer FOREIGN KEY (C_CUSTKEY) REFERENCES OBJECT (ocel_id);

ALTER TABLE
    ORDERS
ADD
    CONSTRAINT fk_object_orders FOREIGN KEY (O_ORDERKEY) REFERENCES OBJECT (ocel_id);

ALTER TABLE
    PART
ADD
    CONSTRAINT fk_object_part_bject FOREIGN KEY (P_PARTKEY) REFERENCES object (ocel_id);

ALTER TABLE
    LINEITEM
ADD
    CONSTRAINT fk_object_lineitem FOREIGN KEY (L_ORDERKEY) REFERENCES OBJECT (ocel_id);

ALTER TABLE
    DELIVERY
ADD
    CONSTRAINT fk_object_delivery FOREIGN KEY (D_DELIVERYKEY) REFERENCES OBJECT (ocel_id);

ALTER TABLE
    PARTSUPP
ADD
    CONSTRAINT fk_object_partsupp FOREIGN KEY (PS_PARTSUPPKEY) REFERENCES OBJECT (ocel_id);


--==-- Prepare event tables --==--
CREATE TABLE event_map_type (
    ocel_type VARCHAR(50) NOT NULL,
    ocel_type_map VARCHAR(50) NOT NULL,
    PRIMARY KEY (ocel_type)
);

INSERT INTO event_map_type (ocel_type, ocel_type_map)
VALUES ('CreateOrder', 'Create Order'),
       ('PickItem', 'Pick Item'),
       ('WrapItem', 'Wrap Item'),
       ('DeliverItems', 'Deliver Items');

CREATE TABLE event (
    ocel_id UUID PRIMARY KEY,
    ocel_type VARCHAR(50) NOT NULL,
    FOREIGN KEY (ocel_type) REFERENCES event_map_type(ocel_type)
);

CREATE TABLE event_CreateOrder (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP, -- other attributes are left out, because they are not relevant
    FOREIGN KEY (ocel_id) REFERENCES event(ocel_id)
);

CREATE TABLE event_PickItem (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP,
    FOREIGN KEY (ocel_id) REFERENCES event(ocel_id)
);

CREATE TABLE event_WrapItem (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP,
    FOREIGN KEY (ocel_id) REFERENCES event(ocel_id)
);

CREATE TABLE event_DeliverItems (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP,
    FOREIGN KEY (ocel_id) REFERENCES event(ocel_id)
);

CREATE TABLE event_object (
    ocel_event_id UUID,
    ocel_object_id INTEGER,
    ocel_qualifier VARCHAR(50),
    FOREIGN KEY (ocel_object_id) REFERENCES object(ocel_id),
    FOREIGN KEY (ocel_event_id) REFERENCES event(ocel_id),
    PRIMARY KEY (ocel_event_id, ocel_object_id, ocel_qualifier)
);
