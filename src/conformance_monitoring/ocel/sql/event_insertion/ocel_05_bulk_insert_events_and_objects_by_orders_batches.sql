--SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE PROCEDURE cm_ocel_1gb.bulk_insert_events_batching_selected_orders(
    exp_id INTEGER,
    batch INTEGER DEFAULT 500,
    dirty BOOLEAN DEFAULT FALSE
)
LANGUAGE plpgsql AS $$
DECLARE
    num_events_inserted    INTEGER   := 0;
    batch_num           INTEGER   := 0;
    processed          INTEGER   := 0;
    max_seen_timestamp TIMESTAMP := NULL;
    last_seen_id       BIGINT    := 0;
    start_time         TIMESTAMP;
    intermediate_time  TIMESTAMP;
    batch_time    INT;
    insertion_time INT;
    constr_type        text;
    active_constr      text;
    start_insertion_time TIMESTAMP;
BEGIN
    SELECT '-infinity'::timestamptz, -1
    INTO max_seen_timestamp, last_seen_id;

    -- fetch info whether constraints are checked via triggers or functions
    SELECT constraint_type, active_constraints
    INTO constr_type, active_constr
    FROM experiments.setup s
    WHERE s.experiment_id = exp_id;

    start_time := clock_timestamp();
    INSERT INTO experiments.results
    VALUES (exp_id, start_time, 0, 0, batch_num);

    LOOP
        batch_num := batch_num + 1;

        EXECUTE FORMAT(
            $sql$ CREATE TEMP TABLE staged_events AS
            SELECT uuid_generate_v4() AS ocel_id, ei.*
            FROM monitoring_base_table.%I ei
            WHERE ei.order_id IN (SELECT so.o_orderkey
                                  FROM monitoring_base_table.selected_orders so
                                  WHERE so.o_orderkey > $1
                                  ORDER BY so.o_orderkey
                                  LIMIT $2)
            ORDER BY ei.event_timestamp ;$sql$,
            CASE WHEN dirty THEN 'events_for_insertion_noisy' ELSE 'events_for_insertion' END
        ) USING last_seen_id, batch;

        IF (SELECT COUNT(*) FROM staged_events) = 0 THEN
            DROP TABLE IF EXISTS staged_events;
            EXIT; -- source exhausted
        END IF;

        SELECT MAX(order_id) INTO last_seen_id FROM staged_events;

        start_insertion_time := clock_timestamp();
        PERFORM insert_batch();
        COMMIT;

        num_events_inserted := num_events_inserted + (SELECT COUNT(*) FROM staged_events);
        RAISE NOTICE 'Batch %: Inserted % events (total so far: %)', batch_num, processed, num_events_inserted;

        DROP TABLE IF EXISTS staged_events;

        IF constr_type = 'functions' THEN
            PERFORM cm_ocel_1gb.check_constraint_functions(active_constr);
            COMMIT;
        END IF;

        intermediate_time := clock_timestamp();
        SELECT EXTRACT(EPOCH FROM (intermediate_time - start_time)) INTO batch_time;
        SELECT EXTRACT(EPOCH FROM (intermediate_time - start_insertion_time)) INTO insertion_time;

        INSERT INTO experiments.results(experiment_id, batch_timestamp, time_measured, events_inserted, batch_no, time_for_insertion)
        VALUES (exp_id, intermediate_time, batch_time, num_events_inserted, batch_num, insertion_time);

    END LOOP;
END;
$$;

CREATE FUNCTION insert_batch() RETURNS void AS $$
    BEGIN
       -- Insert all events from this batch
        INSERT INTO cm_ocel_1gb.event(ocel_id, ocel_type)
        SELECT s.ocel_id,
               CASE s.event_name
                   WHEN 'Create Order' THEN 'CreateOrder'
                   WHEN 'Pick Item' THEN 'PickItem'
                   WHEN 'Wrap Item' THEN 'WrapItem'
                   WHEN 'Deliver Items' THEN 'DeliverItems'
                   END
        FROM staged_events s;

        -- 3) Event-type tables (bulk)

        INSERT INTO cm_ocel_1gb.event_CreateOrder(ocel_id, ocel_time)
        SELECT ocel_id, event_timestamp
        FROM staged_events
        WHERE event_name = 'Create Order';

        INSERT INTO cm_ocel_1gb.event_PickItem(ocel_id, ocel_time)
        SELECT ocel_id, event_timestamp
        FROM staged_events
        WHERE event_name = 'Pick Item';

        INSERT INTO cm_ocel_1gb.event_WrapItem(ocel_id, ocel_time)
        SELECT ocel_id, event_timestamp
        FROM staged_events
        WHERE event_name = 'Wrap Item';

        INSERT INTO cm_ocel_1gb.event_DeliverItems(ocel_id, ocel_time)
        SELECT ocel_id, event_timestamp
        FROM staged_events
        WHERE event_name = 'Deliver Items';

        -- 4) Objects created/required by events
        -- Orders (from Create Order)
        INSERT INTO cm_ocel_1gb.object(ocel_id, object_type)
        SELECT DISTINCT s.order_id, 'ORDER'
        FROM staged_events s
        WHERE s.event_name = 'Create Order'
          AND s.order_id IS NOT NULL
        ON CONFLICT DO NOTHING;

        INSERT INTO cm_ocel_1gb.orders
        SELECT o.*
        FROM staged_events s
                 JOIN monitoring_base_table.orders o
                      ON o.o_orderkey = s.order_id
        WHERE s.event_name = 'Create Order'
        ON CONFLICT DO NOTHING;

        -- Lineitems for those orders
        INSERT INTO cm_ocel_1gb.object(ocel_id, object_type)
        SELECT DISTINCT li.li_lineitemkey, 'LINEITEM'
        FROM staged_events s
                 JOIN monitoring_base_table.lineitem li
                      ON li.l_orderkey = s.order_id
        WHERE s.event_name = 'Create Order'
        ON CONFLICT DO NOTHING;

        INSERT INTO cm_ocel_1gb.lineitem
        SELECT li.*
        FROM staged_events s
                 JOIN monitoring_base_table.lineitem li
                      ON li.l_orderkey = s.order_id
        WHERE s.event_name = 'Create Order'
        ON CONFLICT DO NOTHING;

        -- Delivery objects (from Deliver Items)
        INSERT INTO cm_ocel_1gb.object(ocel_id, object_type)
        SELECT DISTINCT s.d_deliverykey, 'DELIVERY'
        FROM staged_events s
        WHERE s.event_name = 'Deliver Items'
          AND s.d_deliverykey IS NOT NULL
        ON CONFLICT DO NOTHING;

        INSERT INTO cm_ocel_1gb.delivery
        SELECT d.d_deliverykey, d.d_custkey
        FROM staged_events s
                 JOIN monitoring_base_table.delivery d
                      ON d.d_deliverykey = s.d_deliverykey
        WHERE s.event_name = 'Deliver Items'
        ON CONFLICT DO NOTHING;

        -- 5) Object–object links
        -- Order CONTAINS Lineitems
        INSERT INTO cm_ocel_1gb.object_object(source_object_id, target_object_id, qualifier)
        SELECT DISTINCT s.order_id, li.li_lineitemkey, 'CONTAINS'
        FROM staged_events s
                 JOIN monitoring_base_table.lineitem li
                      ON li.l_orderkey = s.order_id
        WHERE s.event_name = 'Create Order'
        ON CONFLICT DO NOTHING;

        -- Customer PLACES Order
        INSERT INTO cm_ocel_1gb.object_object(source_object_id, target_object_id, qualifier)
        SELECT DISTINCT c.c_custkey, s.order_id, 'PLACES'
        FROM staged_events s
                 JOIN monitoring_base_table.orders o
                      ON o.o_orderkey = s.order_id
                 JOIN monitoring_base_table.customer c
                      ON o.o_custkey = c.c_custkey
        WHERE s.event_name = 'Create Order'
        ON CONFLICT DO NOTHING;

        -- Product SUPPLIES Lineitem (via partsuppkey)
        INSERT INTO cm_ocel_1gb.object_object(source_object_id, target_object_id, qualifier)
        SELECT DISTINCT li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES'
        FROM staged_events s
                 JOIN monitoring_base_table.lineitem li
                      ON li.l_orderkey = s.order_id
        WHERE s.event_name = 'Create Order'
        ON CONFLICT DO NOTHING;

        -- Delivery DELIVERS Lineitems
        INSERT INTO cm_ocel_1gb.object_object(source_object_id, target_object_id, qualifier)
        SELECT DISTINCT s.d_deliverykey, li.li_lineitemkey, 'DELIVERS'
        FROM staged_events s
                 JOIN monitoring_base_table.lineitem li
                      ON li.l_deliverykey = s.d_deliverykey
        WHERE s.event_name = 'Deliver Items'
        ON CONFLICT DO NOTHING;

        -- Customer RECEIVES Delivery
        INSERT INTO cm_ocel_1gb.object_object(source_object_id, target_object_id, qualifier)
        SELECT DISTINCT d.d_custkey, s.d_deliverykey, 'RECEIVES'
        FROM staged_events s
                 JOIN monitoring_base_table.delivery d
                      ON d.d_deliverykey = s.d_deliverykey
        WHERE s.event_name = 'Deliver Items'
        ON CONFLICT DO NOTHING;

        -- 6) Event–object links (bulk)
        -- Create Order -> ORDER
        INSERT INTO cm_ocel_1gb.event_object(ocel_event_id, ocel_object_id, ocel_qualifier)
        SELECT s.ocel_id, s.order_id, 'CREATES'
        FROM staged_events s
        WHERE s.event_name = 'Create Order'
          AND s.order_id IS NOT NULL
        ON CONFLICT DO NOTHING;

        -- Pick/Wrap -> LINEITEM
        INSERT INTO cm_ocel_1gb.event_object(ocel_event_id, ocel_object_id, ocel_qualifier)
        SELECT s.ocel_id, s.lineitem_id, 'AFFECTS'
        FROM staged_events s
        WHERE s.event_name IN ('Pick Item', 'Wrap Item')
          AND s.lineitem_id IS NOT NULL
        ON CONFLICT DO NOTHING;

        -- Deliver Items -> DELIVERY
        INSERT INTO cm_ocel_1gb.event_object(ocel_event_id, ocel_object_id, ocel_qualifier)
        SELECT s.ocel_id, s.d_deliverykey, 'CREATES'
        FROM staged_events s
        WHERE s.event_name = 'Deliver Items'
          AND s.d_deliverykey IS NOT NULL
        ON CONFLICT DO NOTHING;
    END;
$$ LANGUAGE plpgsql;