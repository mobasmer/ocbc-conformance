--SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE PROCEDURE bulk_insert_events_by_orders(
    exp_id INTEGER,
    batch INTEGER DEFAULT 10000,
    percent_orders FLOAT DEFAULT 1,
    dirty BOOLEAN DEFAULT FALSE,
    random_seed INT DEFAULT 22
)
    LANGUAGE plpgsql
AS
$$
DECLARE
    events_inserted    INTEGER   := 0;
    batch_no           INTEGER   := 0;
    processed          INTEGER   := 0;
    max_seen_timestamp TIMESTAMP := NULL;
    last_seen_id       BIGINT    := 0;
    start_time         TIMESTAMP;
    intermediate_time  TIMESTAMP;
    time_in_seconds    INT;
    constr_type        text;
    active_constr      text;
    percent_pollute    INT       := 5; -- total pollution is 3*percent_pollute of selected orders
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
    VALUES (exp_id, start_time, 0, 0, batch_no);


    -- Process in batches until we either hit num_events or source exhausts.
    LOOP
        batch_no := batch_no + 1;

        -- Get batch of events to process
        -- Instead of passing 'monitoring_base_table.eventlog_insert' as one string,
        -- pass schema and table separately:
        -- TODO also batch by order s.t. can check whether statement level triggers and functions do not report any issues in that case
        -- TODO define indices on eventlog_insert on orderkey and event_timestamp+event_id
        EXECUTE FORMAT($sql$
          CREATE TEMP TABLE staged_events ON COMMIT DROP AS
          SELECT uuid_generate_v4() AS ocel_id, ei.*
          FROM $I.$I ei
          WHERE (ei.event_timestamp, ei.event_id) > ($1::timestamp, $2::bigint)
          ORDER BY ei.event_timestamp, ei.event_id
          LIMIT $3
        $sql$, 'monitoring_base_table', CASE WHEN dirty THEN 'events_for_insertion_noisy_fk' ELSE 'events_for_insertion' END)
        USING max_seen_timestamp, last_seen_id, batch;

        GET DIAGNOSTICS processed = ROW_COUNT; -- rows staged
        IF processed = 0 THEN
            COMMIT;
            EXIT; -- source exhausted
        END IF;

        SELECT event_timestamp, event_id
        INTO max_seen_timestamp, last_seen_id
        FROM staged_events
        ORDER BY event_timestamp DESC, event_id DESC
        LIMIT 1;

        -- Insert all events from this batch
        --CREATE TEMP TABLE tmp_new_events (ocel_id uuid, ocel_type text) ON COMMIT DROP;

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
        SELECT uuid_generate_v4(), event_timestamp, order_id
        FROM staged_events
        WHERE event_name = 'Create Order';

-- Process all Pick Item events in bulk
        INSERT INTO cm_fk_1gb.event_PickItem(event_id, event_time, epi_orderkey, epi_linenumber)
        SELECT uuid_generate_v4(), event_timestamp, order_id, li_linenumber
        FROM staged_events
        WHERE event_name = 'Pick Item';

-- Process all Wrap Item events in bulk
        INSERT INTO cm_fk_1gb.event_WrapItem(event_id, event_time, ewi_orderkey, ewi_linenumber)
        SELECT uuid_generate_v4(), event_timestamp, order_id, li_linenumber
        FROM staged_events
        WHERE event_name = 'Wrap Item';

-- Process all Deliver Items events in bulk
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
        SELECT uuid_generate_v4(), event_timestamp, d_deliverykey
        FROM staged_events e
        WHERE event_name = 'Deliver Items';

        -- 7) Bookkeeping & commit this batch
        events_inserted := events_inserted + (SELECT COUNT(*) FROM staged_events);
        RAISE NOTICE 'Batch %: Inserted % events (total so far: %)', batch_no, processed, events_inserted;

        COMMIT;  -- make sure all changes are saved before measuring time + serves as end of transaction for deferrable triggers to be activated

        -- CHECK if constraint check is via functions
        IF constr_type = 'functions' THEN
            PERFORM cm_fk_1gb.check_constraint_functions(active_constr);
            COMMIT;
        END IF;

        intermediate_time := clock_timestamp();
        SELECT EXTRACT(EPOCH FROM (intermediate_time - start_time)) INTO time_in_seconds;

        INSERT INTO experiments.results(experiment_id, batch_timestamp, time_measured, events_inserted, batch_no)
        VALUES (exp_id, intermediate_time, time_in_seconds, events_inserted, batch_no);

    END LOOP;
    COMMIT;
END;
$$;

--CALL bulk_insert_events_for_selected_orders(1)