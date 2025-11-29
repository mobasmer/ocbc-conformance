--SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE PROCEDURE bulk_insert_events_batching_selected_orders(
    exp_id INTEGER,
    batch INTEGER DEFAULT 500,
    dirty BOOLEAN DEFAULT FALSE
) AS $$
DECLARE
    num_events_inserted    INTEGER  := 0;
    batch_num         INTEGER   := 0;
    processed          INTEGER   := 0;
    max_seen_timestamp TIMESTAMP := NULL;
    last_seen_id       BIGINT    := 0;
    start_time         TIMESTAMP;
    intermediate_time  TIMESTAMP;
    batch_time    INT;
    insertion_time INT;
    start_insertion_time TIMESTAMP;
    constr_type        text;
    active_constr      text;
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
            CASE WHEN dirty THEN 'events_for_insertion_noisy_fk' ELSE 'events_for_insertion' END
        ) USING last_seen_id, batch;

        IF (SELECT COUNT(*) FROM staged_events) = 0 THEN
            DROP TABLE IF EXISTS staged_events;
            EXIT; -- source exhausted
        END IF;

        SELECT MAX(order_id) INTO last_seen_id FROM staged_events;

        start_insertion_time := clock_timestamp();
        PERFORM insert_fk_batch();
        COMMIT;

        num_events_inserted := num_events_inserted + (SELECT COUNT(*) FROM staged_events);
        RAISE NOTICE 'Batch %: Inserted % events (total so far: %)', batch_num, processed, num_events_inserted;

        DROP TABLE IF EXISTS staged_events;

        IF constr_type = 'functions' THEN
            PERFORM cm_fk_1gb.check_constraint_functions(active_constr);
            COMMIT;
        END IF;

        intermediate_time := clock_timestamp();
        SELECT EXTRACT(EPOCH FROM (intermediate_time - start_time)) INTO batch_time;
        SELECT EXTRACT(EPOCH FROM (intermediate_time - start_insertion_time)) INTO insertion_time;

        INSERT INTO experiments.results(experiment_id, batch_timestamp, time_measured, events_inserted, batch_no, time_for_insertion)
        VALUES (exp_id, intermediate_time, batch_time, num_events_inserted, batch_num, insertion_time);

    END LOOP;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION insert_fk_batch() RETURNS void AS $$
    BEGIN
        -- Process all Create Order events in bulk
        INSERT INTO cm_fk_1gb.orders
        SELECT o.*
        FROM monitoring_base_table.orders o
        WHERE o.o_orderkey IN (SELECT DISTINCT order_id
                               FROM staged_events
                               WHERE event_name = 'Create Order');

        INSERT INTO cm_fk_1gb.lineitem(L_ORDERKEY, L_PARTKEY, L_SUPPKEY, L_LINENUMBER, L_QUANTITY,
                                       L_EXTENDEDPRICE, L_DISCOUNT, L_TAX, L_RETURNFLAG, L_LINESTATUS,
                                       L_SHIPDATE, L_COMMITDATE, L_RECEIPTDATE, L_SHIPINSTRUCT,
                                       L_SHIPMODE, L_COMMENT, LI_LINEITEMKEY, L_PARTSUPPKEY)
        SELECT L_ORDERKEY,
               L_PARTKEY,
               L_SUPPKEY,
               L_LINENUMBER,
               L_QUANTITY,
               L_EXTENDEDPRICE,
               L_DISCOUNT,
               L_TAX,
               L_RETURNFLAG,
               L_LINESTATUS,
               L_SHIPDATE,
               L_COMMITDATE,
               L_RECEIPTDATE,
               L_SHIPINSTRUCT,
               L_SHIPMODE,
               L_COMMENT,
               LI_LINEITEMKEY,
               L_PARTSUPPKEY
        FROM monitoring_base_table.lineitem li
        WHERE li.l_orderkey IN (SELECT DISTINCT order_id
                                FROM staged_events
                                WHERE event_name = 'Create Order');

        INSERT INTO cm_fk_1gb.event_CreateOrder(event_id, event_time, eco_orderkey)
        SELECT ocel_id, event_timestamp, order_id
        FROM staged_events
        WHERE event_name = 'Create Order';

-- Process all Pick Item events in bulk
        INSERT INTO cm_fk_1gb.event_PickItem(event_id, event_time, epi_orderkey, epi_linenumber)
        SELECT ocel_id, event_timestamp, order_id, li_linenumber
        FROM staged_events
        WHERE event_name = 'Pick Item';

-- Process all Wrap Item events in bulk
        INSERT INTO cm_fk_1gb.event_WrapItem(event_id, event_time, ewi_orderkey, ewi_linenumber)
        SELECT ocel_id, event_timestamp, order_id, li_linenumber
        FROM staged_events
        WHERE event_name = 'Wrap Item';

-- Insert all Deliveries in bulk
        INSERT INTO cm_fk_1gb.delivery(d_deliverykey, d_custkey)
        SELECT DISTINCT d.d_deliverykey, d.d_custkey
        FROM monitoring_base_table.delivery d
        WHERE d.d_deliverykey IN (SELECT DISTINCT d_deliverykey
                                  FROM staged_events
                                  WHERE event_name = 'Deliver Items'
                                    AND d_deliverykey IS NOT NULL)
        ON CONFLICT (d_deliverykey) DO NOTHING;

        UPDATE cm_fk_1gb.lineitem cmli
        SET d_deliverykey = edi.d_deliverykey
        FROM (SELECT DISTINCT e.d_deliverykey, li.l_orderkey, li.l_linenumber
              FROM staged_events e
                       JOIN monitoring_base_table.lineitem li ON e.d_deliverykey = li.l_deliverykey
              WHERE e.event_name = 'Deliver Items'
                AND e.d_deliverykey IS NOT NULL) edi
        WHERE cmli.l_orderkey = edi.l_orderkey
          AND cmli.l_linenumber = edi.l_linenumber;

        INSERT INTO cm_fk_1gb.event_DeliverItems(event_id, event_time, edi_deliverykey)
        SELECT ocel_id, event_timestamp, d_deliverykey
        FROM staged_events e
        WHERE event_name = 'Deliver Items';
    END;
$$ LANGUAGE plpgsql;