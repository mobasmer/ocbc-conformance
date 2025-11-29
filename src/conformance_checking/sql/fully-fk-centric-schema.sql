-- Remarks: 
--     - the update-tpc-h.sql script is not required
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

-- add FKs beween object tables
ALTER TABLE
    CUSTOMER
ADD
    CONSTRAINT pk_customer PRIMARY KEY (C_CUSTKEY);

ALTER TABLE
    ORDERS
ADD
    CONSTRAINT pk_orders PRIMARY KEY (O_ORDERKEY);

ALTER TABLE
    PART
ADD
    CONSTRAINT pk_part PRIMARY KEY (P_PARTKEY);

ALTER TABLE
    LINEITEM
ADD
    CONSTRAINT fk_lineitem_delivery FOREIGN KEY (D_DELIVERYKEY) REFERENCES DELIVERY(D_DELIVERYKEY);

ALTER TABLE
    ORDERS
ADD
    CONSTRAINT fk_orders_customer FOREIGN KEY (O_CUSTKEY) REFERENCES CUSTOMER (C_CUSTKEY);

ALTER TABLE
    LINEITEM
ADD
    CONSTRAINT fk_lineitem_order FOREIGN KEY (L_ORDERKEY) REFERENCES ORDERS (O_ORDERKEY),
ADD
    CONSTRAINT fk_part_lineitem FOREIGN KEY (L_PARTKEY) REFERENCES PART (P_PARTKEY);

ALTER TABLE
    DELIVERY
ADD
    CONSTRAINT fk_delivery_customer FOREIGN KEY (C_CUSTKEY) REFERENCES CUSTOMER (C_CUSTKEY);


CREATE TABLE event_CreateOrder (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP,
    -- UNIQUE is required becasue of the 1-to-1 relationship
    ocel_object_id integer UNIQUE,
    CONSTRAINT fk_createOrder_event FOREIGN KEY (ocel_object_id) REFERENCES ORDERS(O_ORDERKEY)
);

CREATE TABLE event_PickItem (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP,
    ocel_object_id integer UNIQUE,
    CONSTRAINT fk_pickItem_event FOREIGN KEY (ocel_object_id) REFERENCES LINEITEM(LI_LINEITEMKEY)
);

CREATE TABLE event_WrapItem (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP,
    ocel_object_id integer UNIQUE,
    CONSTRAINT fk_wrapItem_event FOREIGN KEY (ocel_object_id) REFERENCES LINEITEM(LI_LINEITEMKEY)
);

CREATE TABLE event_DeliverItems (
    ocel_id UUID PRIMARY KEY,
    ocel_time TIMESTAMP,
    ocel_object_id integer UNIQUE,
    CONSTRAINT fk_event_delivery FOREIGN KEY (ocel_object_id) REFERENCES DELIVERY(D_DELIVERYKEY)
);


ALTER TABLE
    orders
ALTER COLUMN
    o_orderdate TYPE TIMESTAMP;

-- UPDATE orders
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
    event_CreateOrder (ocel_id, ocel_time, ocel_object_id)
SELECT
    el.event_id,
    el.event_timestamp,
    el.order_id
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Create Order';

-- Generate Pick Items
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
    JOIN event_CreateOrder co_event ON co_event.ocel_object_id = o.o_orderkey
GROUP BY
    l.li_lineitemkey;

INSERT INTO
    event_PickItem (ocel_id, ocel_time, ocel_object_id)
SELECT
    el.event_id,
    el.event_timestamp,
    el.lineitem_id
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Pick Item';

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
    JOIN event_PickItem pi ON pi.ocel_object_id = li.li_lineitemkey
GROUP BY
    li.li_lineitemkey;

INSERT INTO
    event_WrapItem (ocel_id, ocel_time, ocel_object_id)
SELECT
    el.event_id,
    el.event_timestamp,
    el.lineitem_id
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Wrap Item';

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
    d.d_deliverykey AS d_deliverykey
FROM
    delivery d
    LEFT JOIN lineitem li ON d.d_deliverykey = li.d_deliverykey
    LEFT JOIN event_WrapItem wi ON li.li_lineitemkey = wi.ocel_object_id
GROUP BY
    d.d_deliverykey;

INSERT INTO
    event_DeliverItems (ocel_id, ocel_time, ocel_object_id)
SELECT
    el.event_id,
    el.event_timestamp,
    el.d_deliverykey
FROM
    eventlog_insert el
WHERE
    el.event_name = 'Deliver Items';

-- after script
DROP TABLE eventlog_insert;

CREATE INDEX ON customer(c_custkey);

CREATE INDEX ON delivery(d_deliverykey);

CREATE INDEX ON delivery(c_custkey);

CREATE INDEX ON orders(o_orderkey);

CREATE INDEX ON lineitem(li_lineitemkey);

CREATE INDEX ON delivery(d_deliverykey);

CREATE INDEX ON event_createorder(ocel_object_id);

CREATE INDEX ON event_pickitem(ocel_object_id);

CREATE INDEX ON event_wrapitem(ocel_object_id);

CREATE INDEX ON event_deliveritems(ocel_object_id);

CREATE INDEX ON lineitem(d_deliverykey);

CREATE INDEX ON lineitem(l_orderkey);

CREATE INDEX ON lineitem(l_partkey);

CREATE INDEX ON part(p_partkey);