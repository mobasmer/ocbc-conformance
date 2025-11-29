DROP SCHEMA IF EXISTS ocel_1gb CASCADE;
CREATE SCHEMA ocel_1gb;

DROP EXTENSION IF EXISTS "uuid-ossp" CASCADE;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA ocel_1gb;

SET search_path TO ocel_1gb;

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

--- UPDATE TPCH

-- important to say why I choose this decision with object_type
-- other option is:
-- 1.
-- CREATE TABLE OBJECT (
--     ocel_id INTEGER,
--     object_type VARCHAR(50),
--     PRIMARY KEY (ocel_id),
--     UNIQUE (ocel_id, object_type)
-- ); -> problem with that is the fact that ocel_id will contain duplicated values and it will fail for inserts
-- 2. -> converteverything to uuid -> problem is that the connctions between table will be lost, since the value need to be updated
-- This choosen solution avoid having problem with duplicaed values and it also keeps the relations between tables
SET search_path TO ocel_1gb;

CREATE TABLE OBJECT (
    -- needs to be PK, because uniqueness is required for FKs
    ocel_id INTEGER,
    object_type VARCHAR(50),
    PRIMARY KEY (ocel_id, object_type)
);

-- object_type must be added to ensure uniqueness -> avoid duplicates
ALTER TABLE
    ORDERS
ADD
    COLUMN object_type VARCHAR(50) DEFAULT 'ORDERS';

ALTER TABLE
    LINEITEM
ADD
    COLUMN object_type VARCHAR(50) DEFAULT 'LINEITEM';

ALTER TABLE
    CUSTOMER
ADD
    COLUMN object_type VARCHAR(50) DEFAULT 'CUSTOMER';

ALTER TABLE
    PART
ADD
    COLUMN object_type VARCHAR(50) DEFAULT 'PART';

CREATE TABLE DELIVERY (
    D_DELIVERYKEY SERIAL PRIMARY KEY,
    C_CUSTKEY INTEGER,
    object_type VARCHAR(50) DEFAULT 'DELIVERY'
);

-- Insert data for delviery: for every order insert the customer key
INSERT INTO
    DELIVERY (D_DELIVERYKEY, C_CUSTKEY)
SELECT
    o.o_orderkey,
    o.o_custkey
FROM
    ORDERS o;

ALTER TABLE
    LINEITEM
ADD
    COLUMN D_DELIVERYKEY INTEGER;

UPDATE
    lineitem
SET
    d_deliverykey = d.d_deliverykey
FROM
    delivery d
    JOIN orders o ON o.o_orderkey = d.d_deliverykey
WHERE
    lineitem.l_orderkey = o.o_orderkey;

-- Insert references to object table
-- insert PK for LINEITEM -> to link to the object table
ALTER TABLE
    LINEITEM
ADD
    COLUMN LI_LINEITEMKEY SERIAL,
ADD
    CONSTRAINT pk_lineitem PRIMARY KEY (LI_LINEITEMKEY);

INSERT INTO
    object (ocel_id, object_type)
SELECT
    P_PARTKEY,
    object_type
FROM
    PART
UNION
ALL
SELECT
    C_CUSTKEY,
    object_type
FROM
    CUSTOMER
UNION
ALL
SELECT
    O_ORDERKEY,
    object_type
FROM
    ORDERS
UNION
ALL
SELECT
    LI_LINEITEMKEY,
    object_type
FROM
    LINEITEM
UNION
ALL
SELECT
    D_DELIVERYKEY,
    object_type
FROM
    DELIVERY;

-- add FKs after object table is filled with data
-- Remarks:
--     - IDs are not globally unique
--     - order line table has duplicate ids
--     - maybe an approahc would be to remove entries with duplicate IDs
--     - table don't have PKs
--     - composite FKs between Product (PARTSUPP) and order line (line item)
-- add missing PKs and FKs
ALTER TABLE
    CUSTOMER
ADD
    CONSTRAINT fk_object_customer FOREIGN KEY (C_CUSTKEY, object_type) REFERENCES OBJECT (ocel_id, object_type),
ADD
    CONSTRAINT pk_customer PRIMARY KEY (C_CUSTKEY);

ALTER TABLE
    ORDERS
ADD
    CONSTRAINT pk_orders PRIMARY KEY (O_ORDERKEY),
ADD
    CONSTRAINT fk_object_orders FOREIGN KEY (O_ORDERKEY, object_type) REFERENCES OBJECT (ocel_id, object_type);

ALTER TABLE
    PART
ADD
    CONSTRAINT pk_part PRIMARY KEY (P_PARTKEY),
ADD
    CONSTRAINT fk_object_part_bject FOREIGN KEY (P_PARTKEY, object_type) REFERENCES object (ocel_id, object_type);

ALTER TABLE
    LINEITEM
ADD
    CONSTRAINT fk_object_lineitem FOREIGN KEY (L_ORDERKEY, object_type) REFERENCES OBJECT (ocel_id, object_type);

ALTER TABLE
    DELIVERY
ADD
    CONSTRAINT fk_object_delivery FOREIGN KEY (D_DELIVERYKEY, object_type) REFERENCES OBJECT (ocel_id, object_type);

--- FILL SCHEMA


CREATE TABLE object_object (
    source_object_id INTEGER,
    source_object_type VARCHAR(50),
    target_object_id INTEGER,
    target_object_type VARCHAR(50),
    qualifier VARCHAR(50),
    PRIMARY KEY (
        source_object_id,
        source_object_type,
        target_object_id,
        target_object_type,
        qualifier
    ),
    CONSTRAINT fk_object_source FOREIGN KEY (source_object_id, source_object_type) REFERENCES OBJECT (ocel_id, object_type),
    CONSTRAINT fk_object_target FOREIGN KEY (target_object_id, target_object_type) REFERENCES OBJECT (ocel_id, object_type)
);

-- Source is many
-- Target is one
-- LineItem - Order
INSERT INTO
    object_object (
        source_object_id,
        source_object_type,
        target_object_id,
        target_object_type,
        qualifier
    )
SELECT
    l.l_orderkey AS source_object_id,
    'ORDERS' AS source_object_type,
    l.li_lineitemkey AS target_object_id,
    'LINEITEM' AS target_object_type,
    'Belongs to' AS qualifier
FROM
    lineitem l
WHERE
    l.l_orderkey IS NOT NULL;

-- LineItem - Delivery
INSERT INTO
    object_object (
        source_object_id,
        source_object_type,
        target_object_id,
        target_object_type,
        qualifier
    )
SELECT
    l.li_lineitemkey AS source_object_id,
    'LINEITEM' AS source_object_type,
    l.d_deliverykey AS target_object_id,
    'DELIVERY' AS target_object_type,
    'Delivered in' AS qualifier
FROM
    lineitem l
WHERE
    l.d_deliverykey IS NOT NULL;

-- Orders - Customer
INSERT INTO
    object_object (
        source_object_id,
        source_object_type,
        target_object_id,
        target_object_type,
        qualifier
    )
SELECT
    o.o_orderkey AS source_object_id,
    'ORDERS' AS source_object_type,
    o.o_custkey AS target_object_id,
    'CUSTOMER' AS target_object_type,
    'Placed by' AS qualifier
FROM
    orders o
WHERE
    o.o_custkey IS NOT NULL;

-- LineItem - Part
INSERT INTO
    object_object (
        source_object_id,
        source_object_type,
        target_object_id,
        target_object_type,
        qualifier
    )
SELECT
    l.li_lineitemkey AS source_object_id,
    'LINEITEM' AS source_object_type,
    l.l_partkey AS target_object_id,
    'PART' AS target_object_type,
    'References' AS qualifier
FROM
    lineitem l
WHERE
    l.l_partkey IS NOT NULL;

-- Delivery - Customer
INSERT INTO
    object_object (
        source_object_id,
        source_object_type,
        target_object_id,
        target_object_type,
        qualifier
    )
SELECT
    d.d_deliverykey AS source_object_id,
    'DELIVERY' AS source_object_type,
    d.c_custkey AS target_object_id,
    'CUSTOMER' AS target_object_type,
    'Delivered to' AS qualifier
FROM
    delivery d
WHERE
    d.c_custkey IS NOT NULL;

-- object_map_type
CREATE TABLE object_map_type (
    ocel_type VARCHAR(50) NOT NULL,
    ocel_type_map VARCHAR(50) NOT NULL,
    PRIMARY KEY (ocel_type)
);

INSERT INTO
    object_map_type (ocel_type, ocel_type_map)
SELECT
    DISTINCT object_type,
    'Line Item'
FROM
    lineitem;

INSERT INTO
    object_map_type (ocel_type, ocel_type_map)
SELECT
    DISTINCT object_type,
    'Order'
FROM
    orders;

INSERT INTO
    object_map_type (ocel_type, ocel_type_map)
SELECT
    DISTINCT object_type,
    'Delivery'
FROM
    delivery;

INSERT INTO
    object_map_type (ocel_type, ocel_type_map)
SELECT
    DISTINCT object_type,
    'Customer'
FROM
    customer;

INSERT INTO
    object_map_type (ocel_type, ocel_type_map)
SELECT
    DISTINCT object_type,
    'Product'
FROM
    Part;

ALTER TABLE
    OBJECT
ADD
    CONSTRAINT fk_object_ocel_type FOREIGN KEY (object_type) REFERENCES object_map_type (ocel_type);

CREATE TABLE event_map_type (
    ocel_type VARCHAR(50) NOT NULL,
    ocel_type_map VARCHAR(50) NOT NULL,
    PRIMARY KEY (ocel_type)
);

INSERT INTO
    event_map_type (ocel_type, ocel_type_map)
VALUES
    ('CreateOrder', 'Create Order'),
    ('PickItemForOrder', 'Pick Item'),
    ('WrapItemForOrder', 'Wrap Item'),
    ('DeliverItemsToCustomer', 'Deliver Items');

CREATE TABLE event (
    ocel_id UUID PRIMARY KEY,
    ocel_type VARCHAR(50) NOT NULL,
    FOREIGN KEY (ocel_type) REFERENCES event_map_type(ocel_type)
);

CREATE TABLE event_CreateOrder (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP -- other attributes are left out, because they are not relevant
);

CREATE TABLE event_PickItem (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP
);

CREATE TABLE event_WrapItem (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP
);

CREATE TABLE event_DeliverItems (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP
);

CREATE TABLE event_object (
    ocel_event_id UUID,
    ocel_object_id INT,
    -- Object type is required, becasue object don't habe unqiue identifiers => composite key object_id and object_type
    object_type VARCHAR(50),
    FOREIGN KEY (ocel_object_id, object_type) REFERENCES object(ocel_id, object_type),
    PRIMARY KEY (ocel_event_id, ocel_object_id, object_type)
);

-- Generate Create Order
-- convert DATE to TIMESTAMP in order to have hours, minutes, etc
ALTER TABLE
    orders
ALTER COLUMN
    o_orderdate TYPE TIMESTAMP;

-- UPDATE orders
-- -- additional randomness is added, because orders store date (without hours, minutes, etc) -> therefore randomness of the events of the same day is required
-- SET o_orderdate = o_orderdate + INTERVAL '1 SECOND' * CAST(random() * 86399 AS INTEGER);
CREATE TABLE IF NOT EXISTS eventlog_insert (
    event_id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    event_name varchar(255),
    event_timestamp timestamp,
    order_id integer,
    lineitem_id integer,
    d_deliverykey integer
);

INSERT INTO
    eventlog_insert (event_id, event_name, event_timestamp, order_id)
SELECT
    uuid_generate_v4(),
    'Create Order' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    MAX(
        o.o_orderdate + INTERVAL '1 SECOND' + INTERVAL '1 SECOND' * CAST(random() * 3600 AS INTEGER)
    ) AS event_timestamp,
    o.o_orderkey AS order_id
FROM
    orders o
GROUP BY
    o.o_orderkey;

INSERT INTO
    event_CreateOrder (ocel_id, ocel_time)
SELECT
    el.event_id,
    el.event_timestamp
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Create Order';

INSERT INTO
    event_object (ocel_event_id, ocel_object_id, object_type)
SELECT
    e.event_id AS event_id,
    e.order_id AS object_id,
    'ORDERS'
FROM
    eventlog_insert e
WHERE
    e.event_name = 'Create Order';

-- Gneate Pick Items
INSERT INTO
    eventlog_insert (
        event_id,
        event_name,
        event_timestamp,
        lineitem_id
    )
SELECT
    uuid_generate_v4(),
    'Pick Item' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    MAX(
        co_event.ocel_time + INTERVAL '1 SECOND' + INTERVAL '1 SECOND' * CAST(random() * 3600 AS INTEGER)
    ) AS event_timestamp,
    l.li_lineitemkey AS lineitem_id
FROM
    lineitem l
    JOIN orders o ON l.l_orderkey = o.o_orderkey
    JOIN event_object eto ON (
        o.o_orderkey = eto.ocel_object_id
        AND eto.object_type = o.object_type
    )
    JOIN event_CreateOrder co_event ON co_event.ocel_id = eto.ocel_event_id
GROUP BY
    l.li_lineitemkey;

INSERT INTO
    event_PickItem (ocel_id, ocel_time)
SELECT
    el.event_id,
    el.event_timestamp
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Pick Item';

INSERT INTO
    event_object (ocel_event_id, ocel_object_id, object_type)
SELECT
    e.event_id AS event_id,
    e.lineitem_id AS object_id,
    'LINEITEM'
FROM
    eventlog_insert e
WHERE
    e.event_name = 'Pick Item';

-- Generate Wrap Item
INSERT INTO
    eventlog_insert (
        event_id,
        event_name,
        event_timestamp,
        lineitem_id
    )
SELECT
    uuid_generate_v4(),
    'Wrap Item' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    MAX(
        pi.ocel_time + INTERVAL '1 SECOND' + INTERVAL '1 SECOND' * CAST(random() * 3600 AS INTEGER)
    ) AS event_timestamp,
    li.li_lineitemkey AS lineitem_id
FROM
    lineitem li
    JOIN event_object eto_pi ON (
        eto_pi.ocel_object_id = li.li_lineitemkey
        AND eto_pi.object_type = 'LINEITEM'
    )
    JOIN event_PickItem pi ON pi.ocel_id = ocel_event_id
GROUP BY
    li.li_lineitemkey;

INSERT INTO
    event_WrapItem (ocel_id, ocel_time)
SELECT
    el.event_id,
    el.event_timestamp
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Wrap Item';

INSERT INTO
    event_object (ocel_event_id, ocel_object_id, object_type)
SELECT
    e.event_id AS event_id,
    e.lineitem_id AS object_id,
    'LINEITEM'
FROM
    eventlog_insert e
WHERE
    e.event_name = 'Wrap Item';

-- Generate Deliver Items
INSERT INTO
    eventlog_insert (
        event_id,
        event_name,
        event_timestamp,
        d_deliverykey
    )
SELECT
    uuid_generate_v4(),
    'Deliver Items' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    MAX(
        wi.ocel_time + INTERVAL '1 SECOND' + INTERVAL '1 SECOND' * CAST(random() * 3600 AS INTEGER)
    ) AS event_timestamp,
    d.d_deliverykey AS lineitem_id
FROM
    delivery d
    LEFT JOIN lineitem li ON d.d_deliverykey = li.d_deliverykey
    LEFT JOIN event_object eto_wi ON (
        eto_wi.ocel_object_id = li.li_lineitemkey
        AND eto_wi.object_type = 'LINEITEM'
    )
    LEFT JOIN event_WrapItem wi ON (eto_wi.ocel_event_id = wi.ocel_id)
GROUP BY
    d.d_deliverykey;

INSERT INTO
    event_DeliverItems (ocel_id, ocel_time)
SELECT
    el.event_id,
    el.event_timestamp
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Deliver Items';

INSERT INTO
    event_object (ocel_event_id, ocel_object_id, object_type)
SELECT
    e.event_id AS ocel_event_id,
    e.d_deliverykey AS ocel_object_id,
    'DELIVERY'
FROM
    eventlog_insert e
WHERE
    e.event_name = 'Deliver Items';

-- Populate event table and add FKs
INSERT INTO
    event (ocel_id, ocel_type)
SELECT
    ocel_id,
    'CreateOrder'
FROM
    event_CreateOrder
UNION
ALL
SELECT
    ocel_id,
    'PickItemForOrder'
FROM
    event_PickItem
UNION
ALL
SELECT
    ocel_id,
    'WrapItemForOrder'
FROM
    event_WrapItem
UNION
ALL
SELECT
    ocel_id,
    'DeliverItemsToCustomer'
FROM
    event_DeliverItems;

ALTER TABLE
    event_object
ADD
    CONSTRAINT fk_eventobject_event FOREIGN KEY (ocel_event_id) REFERENCES event(ocel_id);

ALTER TABLE
    event_CreateOrder
ADD
    CONSTRAINT fk_event_createorder FOREIGN KEY (ocel_id) REFERENCES event(ocel_id);

ALTER TABLE
    event_PickItem
ADD
    CONSTRAINT fk_event_pickitem FOREIGN KEY (ocel_id) REFERENCES event(ocel_id);

ALTER TABLE
    event_WrapItem
ADD
    CONSTRAINT fk_event_wrapitem FOREIGN KEY (ocel_id) REFERENCES event(ocel_id);

ALTER TABLE
    event_DeliverItems
ADD
    CONSTRAINT fk_event_deliveryitems FOREIGN KEY (ocel_id) REFERENCES event(ocel_id);

-- after script
DROP TABLE eventlog_insert;

