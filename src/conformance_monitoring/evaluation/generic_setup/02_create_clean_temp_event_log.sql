SET search_path TO monitoring_base_table;
DROP TABLE IF EXISTS eventlog_insert CASCADE;

CREATE OR REPLACE FUNCTION generate_random_timestamp(start_date TIMESTAMP, end_date DATE)
RETURNS TIMESTAMP AS $$
DECLARE
    start_ts TIMESTAMP := start_date::TIMESTAMP;
    end_ts TIMESTAMP := end_date::TIMESTAMP;
    random_seconds INTEGER := CAST(random() * EXTRACT(EPOCH FROM (end_ts - start_ts)) AS INTEGER);
BEGIN
    RETURN start_ts + INTERVAL '1 SECOND' * random_seconds;
END;
$$ LANGUAGE plpgsql;

CREATE TABLE IF NOT EXISTS eventlog_insert (
    event_id SERIAL PRIMARY KEY,
    event_name varchar(255),
    event_timestamp timestamp,
    order_id integer,
    li_linenumber integer,
    lineitem_id integer,
    d_deliverykey integer
);

INSERT INTO
    eventlog_insert (event_name, event_timestamp, order_id)
SELECT
    'Create Order' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    o.o_orderdate + INTERVAL '1 SECOND' + INTERVAL '1 SECOND' * CAST(random() * 50400 AS INTEGER)
    AS event_timestamp,
    o.o_orderkey AS order_id
FROM
    orders o;

-- Generate Pick Items
INSERT INTO
    eventlog_insert (
        event_name,
        event_timestamp,
        lineitem_id,
        order_id,
        li_linenumber
    )
SELECT
    'Pick Item' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    generate_random_timestamp(elo.event_timestamp, l.l_shipdate) AS event_timestamp,
    l.li_lineitemkey,
    l.l_orderkey,
    l.l_linenumber
FROM
    lineitem l
    JOIN orders o ON l.l_orderkey = o.o_orderkey
    JOIN eventlog_insert elo ON elo.order_id = o.o_orderkey
WHERE elo.event_name = 'Create Order';


-- Generate Wrap Item
INSERT INTO
    eventlog_insert (
        event_name,
        event_timestamp,
        lineitem_id,
        order_id,
        li_linenumber
    )
SELECT
    'Wrap Item' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    generate_random_timestamp(elo.event_timestamp, li.l_shipdate) AS event_timestamp,
    li.li_lineitemkey,
    li.l_orderkey,
    li.l_linenumber
FROM
    lineitem li
    JOIN eventlog_insert elo ON elo.lineitem_id = li.li_lineitemkey
WHERE
    elo.event_name = 'Pick Item';

-- Generate Deliver Items
INSERT INTO
    eventlog_insert (
        event_name,
        event_timestamp,
        d_deliverykey
    )
SELECT
    'Deliver Items' AS event_name,
    -- time + 1 SEC + 0-1 SEC
    d.d_deliverydate + INTERVAL '1 SECOND' + INTERVAL '1 SECOND' * CAST(random() * 86399 AS INTEGER) AS event_timestamp,
    d.d_deliverykey AS delivery_id
FROM
    delivery d
    JOIN lineitem li ON d.d_deliverykey = li.l_deliverykey
    JOIN eventlog_insert elo ON elo.lineitem_id = li.li_lineitemkey
WHERE
    elo.event_name = 'Wrap Item'
GROUP BY
    d.d_deliverykey;




