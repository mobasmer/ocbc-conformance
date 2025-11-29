SET search_path TO monitoring_base_table, cm_ocel_1gb;
DROP TABLE IF EXISTS validation_eventlog_insert CASCADE;
DROP EXTENSION IF EXISTS "uuid-ossp" CASCADE;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA monitoring_base_table;

-- Create small dirty event log for testing conformance monitoring
-- Pick a handful of orders and for each order, introduce one of the following noise types

-- Noise  types:
-- Invalid object model:
--  Order <-> Order Line:
--      10a: No line items recorded for an order x
--      10b: No order recorded for line item x
--      10c: Multiple orders recorded for line item x
--  Order Line <-> Delivery:
--      11a: No deliveries recorded for an item  TODO: because eventually may be delivered in future
--      11b: Multiple deliveries recorded for an item x
--      11c: No line items recorded for a delivery x
-- 12: Relation types: an event related to an object that is not supposed to be related to
--          according to model
--          e.g. Create Order event related to customer or pick item to product?
-- Invalid AOC cardinalities: TODO: test difference between relation not there and object/event not there
--  1a: No order created by Create Order event
--  1b: Multiple orders created by Create Order event
--  1c: No create events for an order // -> implicitly covered by test for 6a
--  1d: Multiple create events for an order // -> implicitly covered by test for 6b
--  2a: No line items affected by Pick Item event TODO
--  2b: Multiple line items affected by Pick Item event TODO
--  2c: Multiple pick item events for a line item // -> implicitly covered by test for 7d
--  3a: No line items wrapped by Wrap Item event TODO
--  3b: Multiple line items wrapped by Wrap Item event TODO
--  3c: Multiple wrap item events for a line item // -> implicitly covered by test for 7b
--  4a: No deliver items events for a delivery // -> implicitly covered by test for 8a
--  4b: Multiple deliver items events for a delivery // -> implicitly covered by test for 8b
--  4c: No deliveries affected by Deliver Items event TODO
--  4d: Multiple deliveries affected by Deliver Items event TODO
-- Invalid behavioral constraints:
--  5: No Pick items after Create Order event x
--  6a: No create order event before pick item event x
--  6b: Multiple create order event before pick item event x
--  7a: No wrap item after pick item event x
--  7b: Multiple wrap item after pick item event x
--  7c: No pick items before wrap items event x
--  7d: Multiple pick items before wrap items event x
--  8a: No deliver items after wrap item event x
--  8b: Multiple deliver items after wrap item event x
--  9: No wrap items before deliver items event x

-- Covering all cases: 32 "noisified traces" (test cases) + 1 clean trace for control

DROP TYPE IF EXISTS bcNoiseMode CASCADE;
CREATE TYPE bcNoiseMode AS ENUM ('None', 'NoPickItemEvents', 'NoWrapItemEvents', 'NoDeliverItemsEvents', 'NoCreateOrderEvents',
    'MultipleCreateOrderEvents', 'MultiplePickItemEvents', 'MultipleWrapItemEvents', 'MultipleDeliverItemsEvents');

DROP TYPE IF EXISTS aocNoiseMode CASCADE;
CREATE TYPE aocNoiseMode AS ENUM ('None', 'NoOrderForCreateOrder', 'NoLinkToOrderForCreateOrder',
    'MultipleOrdersForCreateOrder', 'MultipleLinksToOrderForCreateOrder',
    'MultipleLineItemsForPickItem', 'MultipleLineItemsForWrapItem',
    'NoLineItemForPickItem', 'NoLineItemForWrapItem',
    'NoDeliveriesForDeliverItems', 'MultipleDeliveriesForDeliverItems',
    'MultipleLinksToDeliveriesForDeliverItems', 'NoLinkToDeliveryForDeliverItems');

CREATE TABLE IF NOT EXISTS validation_eventlog_insert (
    event_id SERIAL PRIMARY KEY,
    event_name varchar(255),
    event_timestamp timestamp,
    order_id integer,
    li_linenumber integer,
    lineitem_id integer,
    d_deliverykey integer
);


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

CREATE OR REPLACE VIEW validation_orders AS
    SELECT o.*, row_number() over (ORDER BY o_orderkey) AS validation_id FROM ocbc.monitoring_base_table.orders o
    ORDER BY o_orderkey LIMIT 33;

CREATE OR REPLACE FUNCTION ocel_insert_into_event_table(event_uuid UUID, event_name VARCHAR)
RETURNS VOID AS $$
    BEGIN
        -- Insert into event table
        INSERT INTO cm_ocel_1gb.event (ocel_id, ocel_type)
        VALUES (
            event_uuid,
            CASE
                WHEN event_name = 'Create Order' THEN 'CreateOrder'
                WHEN event_name = 'Pick Item' THEN 'PickItem'
                WHEN event_name = 'Wrap Item' THEN 'WrapItem'
                WHEN event_name = 'Deliver Items' THEN 'DeliverItems'
            END
        );
    END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION ocel_insert_into_event_type_table(event_uuid UUID, event_name VARCHAR, event_ts TIMESTAMP)
RETURNS VOID AS $$
    BEGIN
        -- Insert into corresponding event type table
        IF event_name = 'Create Order' THEN
            INSERT INTO cm_ocel_1gb.event_CreateOrder (ocel_id, ocel_time)
            VALUES (event_uuid, event_ts);
        ELSIF event_name = 'Pick Item' THEN
            INSERT INTO cm_ocel_1gb.event_PickItem (ocel_id, ocel_time)
            VALUES (event_uuid, event_ts);
        ELSIF event_name = 'Wrap Item' THEN
            INSERT INTO cm_ocel_1gb.event_WrapItem (ocel_id, ocel_time)
            VALUES (event_uuid, event_ts);
        ELSIF event_name = 'Deliver Items' THEN
            INSERT INTO cm_ocel_1gb.event_DeliverItems (ocel_id, ocel_time)
            VALUES (event_uuid, event_ts);
        END IF;
    END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION ocel_insert_into_ocel_object_table(ocel_id INT, object_type VARCHAR)
RETURNS VOID AS $$
    BEGIN
        INSERT INTO cm_ocel_1gb.object (ocel_id, object_type)
        VALUES (ocel_id, object_type)
        ON CONFLICT DO NOTHING;

        IF object_type = 'ORDER' THEN
            INSERT INTO cm_ocel_1gb.orders
            SELECT *
            FROM monitoring_base_table.orders o
            WHERE o.o_orderkey = ocel_id;
        ELSEIF object_type = 'LINEITEM' THEN
            INSERT INTO cm_ocel_1gb.lineitem
            SELECT *
            FROM monitoring_base_table.lineitem li
            WHERE li.li_lineitemkey = ocel_id;
        ELSEIF object_type = 'DELIVERY' THEN
            INSERT INTO cm_ocel_1gb.delivery
            SELECT  d.d_deliverykey, d.d_custkey
            FROM monitoring_base_table.delivery d
            WHERE d.d_deliverykey = ocel_id;
        END IF;
    END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION ocel_insert_object_object_link(source_id INT, target_id INT, qualifier VARCHAR)
RETURNS VOID AS $$
    BEGIN
        INSERT INTO cm_ocel_1gb.object_object (source_object_id, target_object_id, qualifier)
            SELECT source_id, target_id, qualifier;
    END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION ocel_insert_event_object_link(event_id UUID, object_id INT, qualifier VARCHAR)
RETURNS VOID AS $$
    BEGIN
        INSERT INTO cm_ocel_1gb.event_object (ocel_event_id, ocel_object_id, ocel_qualifier)
            SELECT event_id, object_id, qualifier;
    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS generate_create_order_event(INTEGER);
CREATE OR REPLACE FUNCTION generate_create_order_event(vID INTEGER)
RETURNS validation_eventlog_insert AS $$
DECLARE
    res validation_eventlog_insert;
BEGIN
    INSERT INTO
        validation_eventlog_insert (event_name, event_timestamp, order_id)
    SELECT
        'Create Order' AS event_name,
        -- time + 1 SEC + 0-1 SEC
        o.o_orderdate + INTERVAL '1 SECOND' + INTERVAL '1 SECOND' * CAST(random() * 50400 AS INTEGER)
        AS event_timestamp,
        o.o_orderkey AS order_id
    FROM
        validation_orders o
    WHERE o.validation_id = vID
    RETURNING * INTO res;

    RETURN res;
END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS generate_pick_item_event(INTEGER);
CREATE OR REPLACE FUNCTION  generate_pick_item_event(vID INTEGER)
RETURNS SETOF validation_eventlog_insert AS $$
    BEGIN
        -- Generate Pick Items
        RETURN QUERY
        INSERT INTO
            validation_eventlog_insert (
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
            JOIN validation_orders o ON l.l_orderkey = o.o_orderkey
            JOIN validation_eventlog_insert elo ON elo.order_id = o.o_orderkey
        WHERE elo.event_name = 'Create Order' AND elo.order_id IN (
            SELECT o_orderkey FROM validation_orders WHERE validation_id = vID
        )
        RETURNING *;
    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS generate_wrap_item_events(INTEGER);
CREATE OR REPLACE FUNCTION generate_wrap_item_events(vID INTEGER)
RETURNS SETOF validation_eventlog_insert AS $$
        BEGIN
            RETURN QUERY
            INSERT INTO
                validation_eventlog_insert (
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
                JOIN validation_orders vo ON vo.o_orderkey = li.l_orderkey
                JOIN validation_eventlog_insert elo ON elo.lineitem_id = li.li_lineitemkey
            WHERE
                elo.event_name = 'Pick Item' AND vo.validation_id = vID
            RETURNING *;
    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS generate_deliver_items_event(INTEGER);
CREATE OR REPLACE FUNCTION generate_deliver_items_event(vID INTEGER)
RETURNS SETOF validation_eventlog_insert AS $$
    BEGIN
        RETURN QUERY
        INSERT INTO
            validation_eventlog_insert (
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
            JOIN validation_orders vo ON vo.o_orderkey = li.l_orderkey
            JOIN validation_eventlog_insert elo ON elo.lineitem_id = li.li_lineitemkey
        WHERE
            elo.event_name = 'Wrap Item' AND vID = vo.validation_id
        GROUP BY
            d.d_deliverykey
        RETURNING *;

    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS insert_ocel_pick_item_event;
CREATE OR REPLACE FUNCTION insert_ocel_pick_item_event(ins_event RECORD, aocNoise aocNoiseMode DEFAULT 'None')
RETURNS VOID AS $$
    DECLARE
    event_id UUID;
    BEGIN
        event_id := uuid_generate_v4();
        -- Insert into event table
        PERFORM ocel_insert_into_event_table(event_id, 'Pick Item');
        PERFORM ocel_insert_into_event_type_table(event_id, 'Pick Item', ins_event.event_timestamp);
        -- Link event and line items 'Affect'

        -- Link event and line items 'Affect'
        IF aocNoise = 'MultipleLineItemsForPickItem' THEN
            -- link event to all line items of the same order
            PERFORM ocel_insert_event_object_link(event_id, target_object_id, 'AFFECTS')
            FROM ocbc.cm_ocel_1gb.object_object
            WHERE source_object_id = (SELECT source_object_id FROM ocbc.cm_ocel_1gb.object_object
                                      WHERE target_object_id = ins_event.lineitem_id
                                      AND qualifier = 'CONTAINS'
                                      LIMIT 1);
        ELSIF aocNoise = 'NoLineItemForPickItem' THEN
            -- do not link to any line item
        ELSE
            -- proceed normally
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');
        END IF;

    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS insert_ocel_wrap_item_event;
CREATE OR REPLACE FUNCTION insert_ocel_wrap_item_event(ins_event RECORD, aocNoise aocNoiseMode DEFAULT 'None')
RETURNS VOID AS $$
    DECLARE
    event_id UUID;
    BEGIN
        event_id := uuid_generate_v4();
        -- Insert into event table
        PERFORM ocel_insert_into_event_table(event_id, 'Wrap Item');
        PERFORM ocel_insert_into_event_type_table(event_id, 'Wrap Item', ins_event.event_timestamp);

        -- Link event and line items 'Affect'
        IF aocNoise = 'MultipleLineItemsForWrapItem' THEN
            -- link event to all line items of the same order
            PERFORM ocel_insert_event_object_link(event_id, target_object_id, 'AFFECTS')
            FROM ocbc.cm_ocel_1gb.object_object
            WHERE source_object_id = (SELECT source_object_id FROM ocbc.cm_ocel_1gb.object_object
                                      WHERE target_object_id = ins_event.lineitem_id
                                      AND qualifier = 'CONTAINS'
                                      LIMIT 1);
        ELSIF aocNoise = 'NoLineItemForWrapItem' THEN
            -- do not link to any line item
        ELSE
            -- proceed normally
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');
        END IF;
    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS insert_ocel_deliver_items_event;
CREATE OR REPLACE FUNCTION insert_ocel_deliver_items_event(ins_event RECORD)
RETURNS VOID AS $$
    DECLARE
    event_id UUID;
    BEGIN
        event_id := uuid_generate_v4();
        PERFORM ocel_insert_into_event_table(event_id, 'Deliver Items');
        PERFORM ocel_insert_into_event_type_table(event_id, 'Deliver Items', ins_event.event_timestamp);
        -- Insert delivery object if not exists
        PERFORM ocel_insert_into_ocel_object_table(ins_event.d_deliverykey, 'DELIVERY');
        -- Link delivery object to corresponding line items
        PERFORM ocel_insert_object_object_link(ins_event.d_deliverykey, li.li_lineitemkey, 'DELIVERS')
            FROM monitoring_base_table.lineitem li WHERE li.l_deliverykey = ins_event.d_deliverykey;
        -- Insert object_object link between delivery and customer if not exists
        PERFORM ocel_insert_object_object_link(d.d_custkey, ins_event.d_deliverykey, 'RECEIVES')
            FROM monitoring_base_table.delivery d
            WHERE d.d_deliverykey = ins_event.d_deliverykey;
        -- Link event to delivery object
        PERFORM ocel_insert_event_object_link(event_id, ins_event.d_deliverykey, 'CREATES');
    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS insert_ocel_create_order_event;
CREATE OR REPLACE FUNCTION insert_ocel_create_order_event(ins_event RECORD, aocNoise aocNoiseMode DEFAULT 'None')
RETURNS VOID AS $$
    DECLARE
    event_id UUID;
    BEGIN
        event_id := uuid_generate_v4();
        -- Insert Create Order Ocel event (both in ocel table and in type table)
        PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
        PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);

        IF aocNoise <> 'NoOrderForCreateOrder' THEN
           -- Insert order object into object table if not exists
            PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');

            -- Insert object_object link between customer and order if not exists
            PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
                FROM monitoring_base_table.orders o, monitoring_base_table.customer c
                WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;
        END IF;

        --- Insert corresponding line items
        PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        -- Insert object_object link between line item and product if not exists
        PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;

        IF aocNoise <> 'NoOrderForCreateOrder' THEN
            -- Insert object_object link between order and line items if not exists
            PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
                FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        END IF;

        -- Link event to order object
        IF aocNoise <> 'NoLinkToOrderForCreateOrder' AND aocNoise <> 'NoOrderForCreateOrder' THEN
            PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');
        END IF;
    END;
$$ LANGUAGE plpgsql;

DROP FUNCTION IF EXISTS insert_trace_for_validation_id;
CREATE OR REPLACE FUNCTION insert_trace_for_validation_id(
    vID INTEGER,
    msg VARCHAR,
    bcNoiseMode monitoring_base_table.bcNoiseMode DEFAULT 'None',
    aocNoise monitoring_base_table.aocNoiseMode DEFAULT 'None')
RETURNS VOID AS $$
    DECLARE
        ins_event RECORD;
        event_id UUID;
        add_aoc_noise BOOLEAN := TRUE;
    BEGIN
        RAISE NOTICE 'Validation_ID=%: %', vID, msg;

        IF aocNoise = 'None' THEN
            add_aoc_noise := False;
        end if;

    -- Create Order
        ins_event :=  generate_create_order_event(vID);

        IF NOT bcNoiseMode = 'NoCreateOrderEvents' THEN
            PERFORM insert_ocel_create_order_event(ins_event, aocNoise);
        ELSE
            -- make sure that at least objects are there for follow-up events
            -- Insert order object into object table if not exists
            PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
            --- Insert corresponding line items
            PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
            -- Insert object_object link between order and line items if not exists
            PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
                FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
            -- Insert object_object link between customer and order if not exists
            PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
                FROM monitoring_base_table.orders o, monitoring_base_table.customer c
                WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;
            -- Insert object_object link between line item and product if not exists
            PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
                FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        END IF;

        IF bcNoiseMode = 'MultipleCreateOrderEvents' THEN
            -- Insert again create order event to create multiple create order events
            ins_event :=  generate_create_order_event(vID);
            event_id := uuid_generate_v4();
            -- Insert Create Order Ocel event (both in ocel table and in type table)
            PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
            PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);
            -- Link event to order object
            PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');
        END IF;

    -- Pick item
        -- Insert Pick Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_pick_item_event(vID)
        LOOP
            IF NOT bcNoiseMode = 'NoPickItemEvents' THEN
                IF add_aoc_noise AND (aocNoise::text LIKE '%ForPickItem') THEN
                    -- skip linking to order according to aocNoise
                    PERFORM insert_ocel_pick_item_event(ins_event, aocNoise);
                    add_aoc_noise := FALSE; -- only for first event
                ELSE
                    PERFORM insert_ocel_pick_item_event(ins_event);
                end if;
            END IF;
        END LOOP;

        IF 'MultiplePickItemEvents' = bcNoiseMode THEN
            FOR ins_event IN SELECT * FROM generate_pick_item_event(vID)
            LOOP
                PERFORM insert_ocel_pick_item_event(ins_event);
            END LOOP;
        END IF;

    -- Wrap item
        -- Insert Wrap Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_wrap_item_events(vID)
        LOOP
            IF NOT bcNoiseMode = 'NoWrapItemEvents' THEN
                IF add_aoc_noise AND (aocNoise::text LIKE '%ForWrapItem') THEN
                    -- skip linking to order according to aocNoise
                    PERFORM insert_ocel_wrap_item_event(ins_event, aocNoise);
                    add_aoc_noise := FALSE; -- only for first event
                ELSE
                    PERFORM insert_ocel_wrap_item_event(ins_event);
                end if;
            END IF;
        END LOOP;

         IF bcNoiseMode = 'MultipleWrapItemEvents' THEN
            FOR ins_event IN SELECT * FROM generate_wrap_item_events(vID)
            LOOP
                PERFORM insert_ocel_wrap_item_event(ins_event);
            END LOOP;
        END IF;

    -- Deliver items
        -- Insert Deliver Items Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_deliver_items_event(vID)
            LOOP
                IF NOT bcNoiseMode = 'NoDeliverItemsEvents' THEN
                    IF add_aoc_noise AND (aocNoise::text LIKE '%ForDeliverItems') THEN
                    -- skip linking to order according to aocNoise
                        PERFORM insert_ocel_deliver_items_event(ins_event, aocNoise);
                        add_aoc_noise := FALSE; -- only for first event
                    ELSE
                        PERFORM insert_ocel_deliver_items_event(ins_event);
                    END IF;

                ELSE
                    -- make sure that delivery objects are included nonetheless

                    -- Insert delivery object if not exists
                    PERFORM ocel_insert_into_ocel_object_table(ins_event.d_deliverykey, 'DELIVERY');
                    -- Link delivery object to corresponding line items
                    PERFORM ocel_insert_object_object_link(ins_event.d_deliverykey, li.li_lineitemkey, 'DELIVERS')
                    FROM monitoring_base_table.lineitem li WHERE li.l_deliverykey = ins_event.d_deliverykey;
                    -- Insert object_object link between delivery and customer if not exists
                    PERFORM ocel_insert_object_object_link(d.d_custkey, ins_event.d_deliverykey, 'RECEIVES')
                        FROM monitoring_base_table.delivery d
                        WHERE d.d_deliverykey = ins_event.d_deliverykey;
                END IF;
            END LOOP;

        IF bcNoiseMode = 'MultipleDeliverItemsEvents' THEN
            -- Insert again deliver items events to create multiple deliver items after wrap item even
            FOR ins_event IN SELECT * FROM generate_deliver_items_event(vID)
                LOOP
                    event_id := uuid_generate_v4();
                    PERFORM ocel_insert_into_event_table(event_id, 'Deliver Items');
                    PERFORM ocel_insert_into_event_type_table(event_id, 'Deliver Items', ins_event.event_timestamp);

                    -- Link event to delivery object
                    PERFORM ocel_insert_event_object_link(event_id, ins_event.d_deliverykey, 'CREATES');
                END LOOP;
        end if;

END;
$$ LANGUAGE plpgsql;
COMMIT;
--- ######################################################################## ---
--- START CREATION OF VALIDATION EVENT LOG TABLE AND INSERTION OF EVENTS ---
--- ######################################################################## ---

-----------------------------------------------------------------
--      10a: No line items recorded for an order
-----------------------------------------------------------------
BEGIN;
DO $$
    DECLARE
        event_id UUID;
        ins_event RECORD;
        vId INTEGER := 2;
BEGIN
    RAISE NOTICE 'Validation_ID=% -> 10a: No line items recorded for an order', vId;
    ins_event := generate_create_order_event(vId) ;
    event_id := uuid_generate_v4();
    PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
    PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);
    PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
    PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');
    -- Insert object_object link between customer and order if not exists
    PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
        FROM monitoring_base_table.orders o, monitoring_base_table.customer c
        WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;

    -- no line items so also no pick item event -> should be triggered as well
END;
$$ LANGUAGE  plpgsql;

COMMIT;

-----------------------------------------------------------------
--     10b: No order recorded for line item
-----------------------------------------------------------------
BEGIN;
DO $$
    DECLARE
        event_id UUID;
        ins_event RECORD;
        vId INTEGER := 1;
BEGIN
    RAISE NOTICE 'Validation_ID=% -> 10b: No order recorded for line item', vId;
     -- Create Order
    ins_event := generate_create_order_event(vId);
    event_id := uuid_generate_v4();
    PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
    PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);
    PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
    PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');

    PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
    FROM lineitem li WHERE l_orderkey = ins_event.order_id; -- insert all line items
    PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
        FROM lineitem li WHERE l_orderkey = ins_event.order_id AND li.li_lineitemkey < (
        SELECT MAX(l.li_lineitemkey)
        FROM lineitem l WHERE l.l_orderkey = ins_event.order_id
        ); -- link all but last line item to order

    -- Insert object_object link between customer and order if not exists
    PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
        FROM monitoring_base_table.orders o, monitoring_base_table.customer c
        WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;

    -- Insert object_object link between line item and product if not exists
    PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
        FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;

END;
$$ LANGUAGE  plpgsql;

COMMIT;

-----------------------------------------------------------------
--      10c: Multiple orders recorded for line item
-----------------------------------------------------------------
BEGIN;
DO $$
    DECLARE
        event_id UUID;
        ins_event RECORD;
        vID INTEGER := 3;
BEGIN
    RAISE NOTICE 'Validation_ID=% -> 10c: Multiple orders recorded for line item', vID;
     -- Create Order
    ins_event := generate_create_order_event(3);
    event_id := uuid_generate_v4();
    PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
    PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);
    PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
    PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');

    PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
    FROM lineitem li WHERE l_orderkey = ins_event.order_id; -- insert all line items
    PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
        FROM lineitem li WHERE l_orderkey = ins_event.order_id; -- link all
    PERFORM ocel_insert_object_object_link((SELECT o_orderkey FROM validation_orders WHERE validation_id = 2),
                                           (SELECT MAX(li.li_lineitemkey) FROM lineitem li WHERE l_orderkey = ins_event.order_id),
                                           'CONTAINS'); -- link additional order to line item

    -- Insert object_object link between customer and order if not exists
    PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
        FROM monitoring_base_table.orders o, monitoring_base_table.customer c
        WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;

    -- Insert object_object link between line item and product if not exists
    PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
        FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
END;
$$ LANGUAGE  plpgsql;

COMMIT;

--  Order Line <-> Delivery:
--      11a: No deliveries recorded for an item
-- TODO: Cannot be detected as delivery may happen in future!! We could add an additional check
-- according to business rules that delivery must happen within X days after order ship date
-- and then we could detect this case as well. For now, we skip it.

-----------------------------------------------------------------
-----------------      11c: No line items recorded for a delivery
-----------------------------------------------------------------
BEGIN;
DO $$
    DECLARE
        event_id UUID;
        ins_event RECORD;
        vId INTEGER := 5;
        flag BOOLEAN := FALSE;
BEGIN
     -- Create Order
    RAISE NOTICE 'Validation_ID=% -> 11c: No line items recorded for a delivery.', vID;
    ins_event := generate_create_order_event(vID);
    event_id := uuid_generate_v4();
        -- Insert Create Order Ocel event (both in ocel table and in type table)
        PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
        PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);

         -- Insert order object into object table if not exists
        PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
         --- Insert corresponding line items
        PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
        FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        -- Insert object_object link between order and line items if not exists
        PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        -- Insert object_object link between customer and order if not exists
        PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
            FROM monitoring_base_table.orders o, monitoring_base_table.customer c
            WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;
        -- Insert object_object link between line item and product if not exists
        PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;

        -- Link event to order object
        PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');

    -- Pick item
        -- Insert Pick Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_pick_item_event(vID)
        LOOP
            event_id := uuid_generate_v4();
            -- Insert into event table
            PERFORM ocel_insert_into_event_table(event_id, 'Pick Item');
            PERFORM ocel_insert_into_event_type_table(event_id, 'Pick Item', ins_event.event_timestamp);
            -- Link event and line items 'Affect'
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');

        END LOOP;

    -- Wrap item
        -- Insert Wrap Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_wrap_item_events(vID)
        LOOP
            event_id := uuid_generate_v4();
            -- Insert into event table
            PERFORM ocel_insert_into_event_table(event_id, 'Wrap Item');
            PERFORM ocel_insert_into_event_type_table(event_id, 'Wrap Item', ins_event.event_timestamp);
            -- Link event and line items 'Affect'
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');

        END LOOP;

    -- Deliver items
        -- Insert Deliver Items Ocel event (both in ocel table and in type table)

        FOR ins_event IN SELECT * FROM generate_deliver_items_event(vID)
            LOOP
                event_id := uuid_generate_v4();
                PERFORM ocel_insert_into_event_table(event_id, 'Deliver Items');
                PERFORM ocel_insert_into_event_type_table(event_id, 'Deliver Items', ins_event.event_timestamp);
                -- Insert delivery object if not exists
                PERFORM ocel_insert_into_ocel_object_table(ins_event.d_deliverykey, 'DELIVERY');

                -- Link delivery object to corresponding line items
                -- Only for one line item delivery is added

               IF NOT flag THEN
                   flag := TRUE; -- skip for one line item, one line item = one delivery in that case
               ELSE
                   PERFORM ocel_insert_object_object_link(ins_event.d_deliverykey, li.li_lineitemkey, 'DELIVERS')
                    FROM monitoring_base_table.lineitem li WHERE li.l_deliverykey = ins_event.d_deliverykey;
               END IF;

                -- Insert object_object link between delivery and customer if not exists
                PERFORM ocel_insert_object_object_link(d.d_custkey, ins_event.d_deliverykey, 'RECEIVES')
                    FROM monitoring_base_table.delivery d
                    WHERE d.d_deliverykey = ins_event.d_deliverykey;
                -- Link event to delivery object
                PERFORM ocel_insert_event_object_link(event_id, ins_event.d_deliverykey, 'CREATES');
            END LOOP;

END $$ LANGUAGE plpgsql;
COMMIT;


-----------------------------------------------------------------
--      11b: Multiple deliveries recorded for a line item
-----------------------------------------------------------------
BEGIN;
DO $$
    DECLARE
        event_id UUID;
        ins_event RECORD;
        vId INTEGER := 4;
BEGIN
     -- Create Order
    RAISE NOTICE 'Validation_ID=% -> 11b: Multiple deliveries recorded for a line item.', vID;
    ins_event :=  generate_create_order_event(vID);
    event_id := uuid_generate_v4();
        -- Insert Create Order Ocel event (both in ocel table and in type table)
        PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
        PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);

         -- Insert order object into object table if not exists
        PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
         --- Insert corresponding line items
        PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
        FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        -- Insert object_object link between order and line items if not exists
        PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        -- Insert object_object link between customer and order if not exists
        PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
            FROM monitoring_base_table.orders o, monitoring_base_table.customer c
            WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;
        -- Insert object_object link between line item and product if not exists
        PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;

        -- Link event to order object
        PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');

    -- Pick item
        -- Insert Pick Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_pick_item_event(vID)
        LOOP
            event_id := uuid_generate_v4();
            -- Insert into event table
            PERFORM ocel_insert_into_event_table(event_id, 'Pick Item');
            PERFORM ocel_insert_into_event_type_table(event_id, 'Pick Item', ins_event.event_timestamp);
            -- Link event and line items 'Affect'
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');

        END LOOP;

    -- Wrap item
        -- Insert Wrap Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_wrap_item_events(vID)
        LOOP
            event_id := uuid_generate_v4();
            -- Insert into event table
            PERFORM ocel_insert_into_event_table(event_id, 'Wrap Item');
            PERFORM ocel_insert_into_event_type_table(event_id, 'Wrap Item', ins_event.event_timestamp);
            -- Link event and line items 'Affect'
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');

        END LOOP;

    -- Deliver items
        -- Insert Deliver Items Ocel event (both in ocel table and in type table)

        FOR ins_event IN SELECT * FROM generate_deliver_items_event(vID)
            LOOP
                event_id := uuid_generate_v4();
                PERFORM ocel_insert_into_event_table(event_id, 'Deliver Items');
                PERFORM ocel_insert_into_event_type_table(event_id, 'Deliver Items', ins_event.event_timestamp);
                -- Insert delivery object if not exists
                PERFORM ocel_insert_into_ocel_object_table(ins_event.d_deliverykey, 'DELIVERY');

                -- Link delivery object to corresponding line items
                -- Only for one line item delivery is added

               PERFORM ocel_insert_object_object_link(ins_event.d_deliverykey, li.li_lineitemkey, 'DELIVERS')
                    FROM monitoring_base_table.lineitem li WHERE li.l_deliverykey = ins_event.d_deliverykey;

                -- add additional link to existing delivery
               PERFORM ocel_insert_object_object_link(14732501, li.li_lineitemkey, 'DELIVERS')
                FROM monitoring_base_table.lineitem li WHERE li.l_deliverykey = ins_event.d_deliverykey;

                -- Insert object_object link between delivery and customer if not exists
                PERFORM ocel_insert_object_object_link(d.d_custkey, ins_event.d_deliverykey, 'RECEIVES')
                    FROM monitoring_base_table.delivery d
                    WHERE d.d_deliverykey = ins_event.d_deliverykey;
                -- Link event to delivery object
                PERFORM ocel_insert_event_object_link(event_id, ins_event.d_deliverykey, 'CREATES');
            END LOOP;

END $$ LANGUAGE plpgsql;
COMMIT;


-----------------------------------------------------------------
--  12: Relation types: an event related an object that is not supposed to be related to
--      according to model e.g. Create Order event related to customer or pick item to product?
-----------------------------------------------------------------
BEGIN;
DO $$
    DECLARE
        event_id UUID;
        ins_event RECORD;
        vId INTEGER := 6;
BEGIN
    RAISE NOTICE 'Validation_ID=% -> 12: Relation types: an event related an object that is not supposed to be related to according to model', vId;
     -- Create Order
    ins_event := generate_create_order_event(vId);
    event_id := uuid_generate_v4();
    PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
    PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);
    PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
    PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');
    PERFORM ocel_insert_event_object_link(event_id, o.o_custkey, 'TRIGGEREDBY') -- invalid relation type
        FROM monitoring_base_table.orders o
        WHERE o.o_orderkey = ins_event.order_id;

    PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
    FROM lineitem li WHERE l_orderkey = ins_event.order_id; -- insert all line items
    PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
        FROM lineitem li WHERE l_orderkey = ins_event.order_id; -- link all but last line item to order

    -- Insert object_object link between customer and order if not exists
    PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
        FROM monitoring_base_table.orders o, monitoring_base_table.customer c
        WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;

    -- Insert object_object link between line item and product if not exists
    PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
        FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;

END;
$$ LANGUAGE  plpgsql;

COMMIT;


-----------------------------------------------------------------
-----------------------------------------------------------------
-----------------------------------------------------------------
-- Invalid AOC cardinalities
-----------------------------------------------------------------
-----------------------------------------------------------------
-----------------------------------------------------------------
--  1a: No order created by Create Order event TODO
    -- Object missing
    DO $$
    BEGIN
        PERFORM insert_trace_for_validation_id(17, '1a: No order created by Create Order event -- missing object',
                                           aocNoise := 'NoOrderForCreateOrder');
    END $$ LANGUAGE plpgsql;
    COMMIT;

    -- Link missing
    DO $$
    BEGIN
        PERFORM insert_trace_for_validation_id(18, '1a: No order created by Create Order event -- missing link',
                                           aocNoise := 'NoLinkToOrderForCreateOrder');
    END $$ LANGUAGE plpgsql;
    COMMIT;

--  1b: Multiple orders created by Create Order event TODO
--  1c: No create events for an order // -> implicitly covered by test for 6a x
--  1d: Multiple create events for an order // -> implicitly covered by test for 6b x
--  2a: No line items affected by Pick Item event TODO
    DO $$
    BEGIN
        PERFORM insert_trace_for_validation_id(20, '2b: No line items affected by Pick Item event',
                                           aocNoise := 'NoLineItemForPickItem');
    END $$ LANGUAGE plpgsql;
    COMMIT;
--  2b: Multiple line items affected by Pick Item event TODO
    DO $$
    BEGIN
        PERFORM insert_trace_for_validation_id(21, '2b: Multiple line items affected by Pick Item event',
                                           aocNoise := 'MultipleLineItemsForPickItem');
    END $$ LANGUAGE plpgsql;
    COMMIT;
--  2c: Multiple pick item events for a line item // -> implicitly covered by test for 7d x
--  3a: No line items wrapped by Wrap Item event TODO
    DO $$
    BEGIN
        PERFORM insert_trace_for_validation_id(22, '3a: No line items wrapped by Wrap Item event',
                                           aocNoise := 'NoLineItemForWrapItem');
    END $$ LANGUAGE plpgsql;
    COMMIT;
--  3b: Multiple line items wrapped by Wrap Item event TODO
    DO $$
    BEGIN
        PERFORM insert_trace_for_validation_id(23, '3b: Multiple line items wrapped by Wrap Item event',
                                           aocNoise := 'MultipleLineItemsForWrapItem');
    END $$ LANGUAGE plpgsql;
    COMMIT;
--  3c: Multiple wrap item events for a line item // -> implicitly covered by test for 7b x
--  4a: No deliver items events for a delivery // -> implicitly covered by test for 8a x
--  4b: Multiple deliver items events for a delivery // -> implicitly covered by test for 8b x
--  4c: No deliveries affected by Deliver Items event TODO
--  4d: Multiple deliveries affected by Deliver Items event TODO

-----------------------------------------------------------------
-----------------------------------------------------------------
-----------------------------------------------------------------
-- Invalid behavioral constraints:
-----------------------------------------------------------------
-----------------------------------------------------------------
-----------------------------------------------------------------

-----------------------------------------------------------------
--  5: No Pick items after Create Order event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(7, '5: No Pick items after Create Order event',
                                           'NoPickItemEvents');
END $$ LANGUAGE plpgsql;
COMMIT;

DO $$
DECLARE
    rec RECORD;
BEGIN
    FOR rec IN SELECT * FROM response_constraint_status rcs
                JOIN ocbc.cm_ocel_1gb.response_constraint_definition rcd ON rcs.constraint_def = rcd.id
                JOIN constraint_variant ON rcd.constraint_variant = constraint_variant.id
                WHERE variant_name = 'Response' AND rcd.reference_activity = 'CreateOrder' AND rcd.target_activity = 'PickItem' AND rcs.reference_object = 10216039
    LOOP
        RAISE NOTICE 'Row: %', rec;
    END LOOP;
END $$;

-----------------------------------------------------------------
--  6a: No create order event before pick item event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(8, '6a: No create order event before pick item event',
                                           'NoCreateOrderEvents');
END $$ LANGUAGE plpgsql;
COMMIT;

-----------------------------------------------------------------
--  6b: Multiple create order event before pick item event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(9, '6b: Multiple create order event before pick item event',
                                           'MultipleCreateOrderEvents');
END $$ LANGUAGE plpgsql;
COMMIT;

-----------------------------------------------------------------
--  7a: No wrap item after pick item event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(10, '7a: No wrap item after pick item event',
                                           'NoWrapItemEvents');
END $$ LANGUAGE plpgsql;
COMMIT;


DO $$
DECLARE
    rec RECORD;
BEGIN
    FOR rec IN SELECT * FROM response_constraint_status rcs
                JOIN ocbc.cm_ocel_1gb.response_constraint_definition rcd ON rcs.constraint_def = rcd.id
                JOIN constraint_variant ON rcd.constraint_variant = constraint_variant.id
                WHERE variant_name = 'Unary Response' AND rcd.reference_activity = 'PickItem' AND rcd.target_activity = 'WrapItem'
    LOOP
        RAISE NOTICE 'Row: %', rec;
    END LOOP;
END $$;

-----------------------------------------------------------------
--  7b: Multiple wrap item after pick item event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(11, '7b: Multiple wrap item after pick item event',
            'MultipleWrapItemEvents');
END $$ LANGUAGE plpgsql;
COMMIT;

DO $$
DECLARE
    rec RECORD;
BEGIN
    FOR rec IN SELECT * FROM response_constraint_status rcs
                JOIN ocbc.cm_ocel_1gb.response_constraint_definition rcd ON rcs.constraint_def = rcd.id
                JOIN constraint_variant ON rcd.constraint_variant = constraint_variant.id
                WHERE variant_name = 'Unary Response' AND rcd.reference_activity = 'PickItem' AND rcd.target_activity = 'WrapItem'
    LOOP
        RAISE NOTICE 'Row: %', rec;
    END LOOP;

END $$;


-----------------------------------------------------------------
----------------------  7c: No pick items before wrap items event
-----------------------------------------------------------------

DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(12, '7c: No pick items before wrap items event',
            'NoPickItemEvents');
END $$ LANGUAGE plpgsql;
COMMIT;


-----------------------------------------------------------------
----------------  7d: Multiple pick items before wrap items event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(13, '7d: Multiple pick items before wrap items event',
            'MultiplePickItemEvents');
END $$ LANGUAGE plpgsql;
COMMIT;


-----------------------------------------------------------------
---------------------  8a: No deliver items after wrap item event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(14, '8a: No deliver items after wrap item event',
            'NoDeliverItemsEvents');
END $$ LANGUAGE plpgsql;
COMMIT;

DO $$
DECLARE
    rec RECORD;
BEGIN
    FOR rec IN SELECT * FROM response_constraint_status rcs
                JOIN ocbc.cm_ocel_1gb.response_constraint_definition rcd ON rcs.constraint_def = rcd.id
                JOIN constraint_variant ON rcd.constraint_variant = constraint_variant.id
                WHERE variant_name = 'Unary Response' AND rcd.reference_activity = 'WrapItem' AND rcd.target_activity = 'DeliverItems'
    LOOP
        RAISE NOTICE 'Row: %', rec;
    END LOOP;
END $$;

-----------------------------------------------------------------
---------------  8b: Multiple deliver items after wrap item event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(15, ' 8b: Multiple deliver items after wrap item event',
            'MultipleDeliverItemsEvents');
END $$ LANGUAGE plpgsql;
COMMIT;

DO $$
DECLARE
    rec RECORD;
BEGIN
    FOR rec IN SELECT * FROM response_constraint_status rcs
                JOIN ocbc.cm_ocel_1gb.response_constraint_definition rcd ON rcs.constraint_def = rcd.id
                JOIN constraint_variant ON rcd.constraint_variant = constraint_variant.id
                WHERE variant_name = 'Unary Response' AND rcd.reference_activity = 'WrapItem' AND rcd.target_activity = 'DeliverItems'
    LOOP
        RAISE NOTICE 'Row: %', rec;
    END LOOP;
END $$;

-----------------------------------------------------------------
--------------------  9: No wrap items before deliver items event
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(16, ' 9: No wrap items before deliver items event', 'NoWrapItemEvents');
END $$ LANGUAGE plpgsql;
COMMIT;


-----------------------------------------------------------------
----------------------------------------  Clean trace for control
-----------------------------------------------------------------
DO $$
BEGIN
    PERFORM insert_trace_for_validation_id(33, 'Clean trace for control','None');
END $$ LANGUAGE plpgsql;
COMMIT;

/*
BEGIN;
DO $$
    DECLARE
        event_id UUID;
        ins_event RECORD;
        vID INTEGER := 33;
BEGIN
    RAISE NOTICE 'Clean trace for control - Validation_ID=%', vID;

    -- Create Order
    ins_event :=  generate_create_order_event(vID);
    event_id := uuid_generate_v4();
        -- Insert Create Order Ocel event (both in ocel table and in type table)
        PERFORM ocel_insert_into_event_table(event_id, 'Create Order');
        PERFORM ocel_insert_into_event_type_table(event_id, 'Create Order', ins_event.event_timestamp);

         -- Insert order object into object table if not exists
        PERFORM ocel_insert_into_ocel_object_table(ins_event.order_id, 'ORDER');
         --- Insert corresponding line items
        PERFORM ocel_insert_into_ocel_object_table(li.li_lineitemkey, 'LINEITEM')
        FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        -- Insert object_object link between order and line items if not exists
        PERFORM ocel_insert_object_object_link(ins_event.order_id, li.li_lineitemkey, 'CONTAINS')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;
        -- Insert object_object link between customer and order if not exists
        PERFORM ocel_insert_object_object_link(c.c_custkey, ins_event.order_id, 'PLACES')
            FROM monitoring_base_table.orders o, monitoring_base_table.customer c
            WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = ins_event.order_id;
        -- Insert object_object link between line item and product if not exists
        PERFORM ocel_insert_object_object_link(li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES')
            FROM monitoring_base_table.lineitem li WHERE l_orderkey = ins_event.order_id;

        -- Link event to order object
        PERFORM ocel_insert_event_object_link(event_id, ins_event.order_id, 'CREATE');

    -- Pick item
        -- Insert Pick Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_pick_item_event(vID)
        LOOP
            event_id := uuid_generate_v4();
            -- Insert into event table
            PERFORM ocel_insert_into_event_table(event_id, 'Pick Item');
            PERFORM ocel_insert_into_event_type_table(event_id, 'Pick Item', ins_event.event_timestamp);
            -- Link event and line items 'Affect'
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');

        END LOOP;

    -- Wrap item
        -- Insert Wrap Item Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_wrap_item_events(vID)
        LOOP
            event_id := uuid_generate_v4();
            -- Insert into event table
            PERFORM ocel_insert_into_event_table(event_id, 'Wrap Item');
            PERFORM ocel_insert_into_event_type_table(event_id, 'Wrap Item', ins_event.event_timestamp);
            -- Link event and line items 'Affect'
            PERFORM ocel_insert_event_object_link(event_id, ins_event.lineitem_id, 'AFFECTS');

        END LOOP;

    -- Deliver items
        -- Insert Deliver Items Ocel event (both in ocel table and in type table)
        FOR ins_event IN SELECT * FROM generate_deliver_items_event(vID)
            LOOP
                event_id := uuid_generate_v4();
                PERFORM ocel_insert_into_event_table(event_id, 'Deliver Items');
                PERFORM ocel_insert_into_event_type_table(event_id, 'Deliver Items', ins_event.event_timestamp);
                -- Insert delivery object if not exists
                PERFORM ocel_insert_into_ocel_object_table(ins_event.d_deliverykey, 'DELIVERY');
                -- Link delivery object to corresponding line items
                PERFORM ocel_insert_object_object_link(ins_event.d_deliverykey, li.li_lineitemkey, 'DELIVERS')
                    FROM monitoring_base_table.lineitem li WHERE li.l_deliverykey = ins_event.d_deliverykey;
                -- Insert object_object link between delivery and customer if not exists
                PERFORM ocel_insert_object_object_link(d.d_custkey, ins_event.d_deliverykey, 'RECEIVES')
                    FROM monitoring_base_table.delivery d
                    WHERE d.d_deliverykey = ins_event.d_deliverykey;
                -- Link event to delivery object
                PERFORM ocel_insert_event_object_link(event_id, ins_event.d_deliverykey, 'CREATES');
            END LOOP;

END $$ LANGUAGE plpgsql;
COMMIT;*/









