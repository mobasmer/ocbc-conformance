CREATE OR REPLACE PROCEDURE bulk_insert_events(
    exp_id INTEGER,
    batch         INTEGER  DEFAULT 10000,
    num_events    INTEGER  DEFAULT 10000,
    dirty         BOOLEAN DEFAULT FALSE
)
LANGUAGE plpgsql
AS $$
DECLARE
    events_inserted INTEGER := 0;
    batch_no        INTEGER := 0;
    processed       INTEGER := 0;
    max_seen_timestamp TIMESTAMP := NULL;
    last_seen_id   BIGINT := 0;
    start_time TIMESTAMP;
    intermediate_time TIMESTAMP;
    time_in_seconds INT;
    constr_type text;
    active_constr text;
BEGIN
    SELECT '-infinity'::timestamptz, -1
           INTO max_seen_timestamp, last_seen_id;

    start_time := clock_timestamp();
    INSERT INTO experiments.results
        VALUES (exp_id, start_time, 0, 0, batch_no);

    -- fetch info whether constraints are checked via triggers or functions
    SELECT constraint_type, active_constraints INTO constr_type, active_constr
    FROM experiments.setup s
    WHERE s.experiment_id = exp_id;

   --EXECUTE format($sql$
   --   CREATE VIEW relevant_orders AS
   --   SELECT uuid_generate_v4() AS ocel_id, ei.*
   --   FROM %I.%I ei
   --     (SELECT o.order_key
   --   WHERE (ei.event_timestamp, ei.event_id) > ($1::timestamp, $2::bigint)
   --   ORDER BY ei.event_timestamp, ei.event_id
   --   LIMIT $3
   -- $sql$, 'monitoring_base_table',
   --        CASE WHEN dirty THEN 'eventlog_insert_dirty' ELSE 'eventlog_insert' END)
   -- USING num_orders)

    -- Process in batches until we either hit num_events or source exhausts.
    WHILE events_inserted < num_events LOOP
        batch_no := batch_no + 1;

        -- Get batch of events to process
        -- Instead of passing 'monitoring_base_table.eventlog_insert' as one string,
        -- pass schema and table separately:
        EXECUTE format($sql$ WITH
            selected_orders AS
            (SELECT * FROM monitoring_base_table.orders ORDER BY o_orderkey LIMIT $1),
            selected_create_order_events AS
            (SELECT * FROM monitoring_base_table.eventlog_insert ei
                      WHERE ei.order_id IN (SELECT so.o_orderkey FROM selected_orders so) AND ei.event_name = 'Create Order'),
            selected_item_events AS
            (SELECT * FROM monitoring_base_table.eventlog_insert ei
                      WHERE ei.lineitem_id IN (SELECT li.li_lineitemkey FROM selected_orders so JOIN monitoring_base_table.lineitem li ON
                      so.o_orderkey = li.l_orderkey) AND (ei.event_name = 'Pick Item' OR ei.event_name = 'Wrap Item')),
            selected_delivery_events AS
            (SELECT * FROM monitoring_base_table.eventlog_insert ei
                      WHERE ei.d_deliverykey IN (SELECT li.l_deliverykey FROM selected_orders so JOIN monitoring_base_table.lineitem li ON
                      so.o_orderkey = li.l_orderkey WHERE li.l_deliverykey IS NOT NULL AND ei.event_name = 'Deliver Items' ))

            (SELECT * FROM
                    (SELECT * FROM selected_create_order_events
                      UNION
                    SELECT * FROM selected_item_events
                     UNION
                    SELECT * FROM selected_delivery_events)
                      AS all_events
                    ORDER BY all_events.event_timestamp ASC);$sql$) USING num_events;

        EXECUTE format($sql$
          CREATE TEMP TABLE staged_events ON COMMIT DROP AS
          SELECT uuid_generate_v4() AS ocel_id, ei.*
          FROM %I.%I ei
          WHERE (ei.event_timestamp, ei.event_id) > ($1::timestamp, $2::bigint)
          ORDER BY ei.event_timestamp, ei.event_id
          LIMIT $3
        $sql$, 'monitoring_base_table',
               CASE WHEN dirty THEN 'eventlog_insert_dirty' ELSE 'eventlog_insert' END)
        USING max_seen_timestamp, last_seen_id, LEAST(batch, num_events - events_inserted);


        GET DIAGNOSTICS processed = ROW_COUNT;   -- rows staged
        IF processed = 0 THEN
            COMMIT;
            EXIT;  -- source exhausted
        END IF;

        SELECT event_timestamp, event_id INTO max_seen_timestamp, last_seen_id
            FROM staged_events ORDER BY event_timestamp DESC, event_id DESC LIMIT 1;

--         IF NOT dirty THEN
--         OPEN event_cursor FOR
--             SELECT * FROM monitoring_base_table.eventlog_insert
--             ORDER BY event_timestamp LIMIT num_events;
--         ELSE
--             OPEN event_cursor FOR
--                 SELECT * FROM monitoring_base_table.eventlog_insert_dirty
--                 ORDER BY event_timestamp LIMIT num_events;
--         END IF;

        -- Insert all events from this batch
        CREATE TEMP TABLE tmp_new_events (ocel_id uuid, ocel_type text) ON COMMIT DROP;

        INSERT INTO cm_ocel_1gb.event(ocel_id, ocel_type)
        SELECT
            s.ocel_id,
            CASE s.event_name
                WHEN 'Create Order'   THEN 'CreateOrder'
                WHEN 'Pick Item'      THEN 'PickItem'
                WHEN 'Wrap Item'      THEN 'WrapItem'
                WHEN 'Deliver Items'  THEN 'DeliverItems'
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
        WHERE s.event_name IN ('Pick Item','Wrap Item')
          AND s.lineitem_id IS NOT NULL
        ON CONFLICT DO NOTHING;

        -- Deliver Items -> DELIVERY
        INSERT INTO cm_ocel_1gb.event_object(ocel_event_id, ocel_object_id, ocel_qualifier)
        SELECT s.ocel_id, s.d_deliverykey, 'CREATES'
        FROM staged_events s
        WHERE s.event_name = 'Deliver Items'
          AND s.d_deliverykey IS NOT NULL
        ON CONFLICT DO NOTHING;

        -- CHECK if constraint check is via functions
        IF constr_type = 'functions' THEN
            PERFORM cm_ocel_1gb.check_constraint_functions(active_constr);
        END IF;

        -- 7) Bookkeeping & commit this batch
        events_inserted := events_inserted + (SELECT COUNT(*) FROM staged_events);
        RAISE NOTICE 'Batch %: Inserted % events (total so far: %)', batch_no, processed, events_inserted;

        COMMIT;  -- make sure all changes are saved before measuring time + serves as end of transaction for deferrable triggers to be activated

        intermediate_time := clock_timestamp();
        SELECT EXTRACT(EPOCH FROM (intermediate_time - start_time)) INTO time_in_seconds;

        INSERT INTO experiments.results(experiment_id, batch_timestamp, time_measured, events_inserted, batch_no)
        VALUES (exp_id, intermediate_time, time_in_seconds, events_inserted, batch_no);

        COMMIT;
    END LOOP;
END;
$$;
