-- type 1

-- orders -> lineitems
-- NOT NULL constraint has to be removed
ALTER TABLE lineitem 
ALTER COLUMN l_orderkey DROP NOT NULL;

UPDATE lineitem
SET l_orderkey = NULL
WHERE l_orderkey IN (
    SELECT l_orderkey
    FROM lineitem
    LIMIT 2
);


-- orders -> custoemrs
ALTER TABLE orders 
ALTER COLUMN o_custkey DROP NOT NULL;


UPDATE orders
SET o_custkey = NULL
WHERE o_custkey IN (
    SELECT o_custkey
    FROM orders
    LIMIT 2
);


-- type9: updates ocel_time of Pick Items - 1 hours
UPDATE event
SET ocel_time = ocel_time - INTERVAL '2 HOURS'
WHERE e_eventkey IN (
    SELECT e_eventkey
    FROM event
    WHERE event_type_id = (
        SELECT et_eventtypekey
        FROM event_type
        WHERE event_name = 'Pick Item'
    )
    LIMIT 2
);


-- type 4
INSERT INTO event_type (ET_EVENTTYPEKEY, event_name) VALUES 
    (5, 'Non-conforming Event');


UPDATE event
SET event_type_id = 5
WHERE e_eventkey IN (
    SELECT e_eventkey
    FROM event
    LIMIT 2
);
