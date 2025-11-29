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