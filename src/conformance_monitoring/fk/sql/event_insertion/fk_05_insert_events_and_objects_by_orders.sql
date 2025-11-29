CREATE OR REPLACE PROCEDURE insert_events_by_orders(exp_id INTEGER,
                                            batch INTEGER DEFAULT 1,
                                            percent_orders FLOAT DEFAULT 1,
                                            dirty BOOLEAN DEFAULT FALSE,
                                            random_seed INT DEFAULT 22)
LANGUAGE plpgsql
AS $$
DECLARE
    rec RECORD;
    counter INTEGER;  -- Counter to track the number of processed events
    event_uuid UUID;  -- Declare a variable to hold the generated UUID
    batch_number INTEGER; -- To track batch numbers
    num_events_inserted INTEGER := 0;
    start_time TIMESTAMP;
    intermediate_time TIMESTAMP;
    time_in_seconds INT;
    percent_pollute INT := 5;
BEGIN
    -- Initialize experiment run
    counter := 0;
    batch_number := 1;

    start_time := NOW();
    INSERT INTO experiments.results
        VALUES (exp_id, start_time, 0, 0, 0);

    -- Loop through sorted rows from events_to_insert
    -- FOR rec IN event_cursor
    FOR REC IN SELECT * FROM FORMAT('''SELECT * FROM monitoring_base_table.$I ei ORDER BY ei.event_timestamp ASCENDING''', CASE WHEN dirty THEN 'events_for_insertion_noisy_fk' ELSE 'events_for_insertion' END)
    LOOP
        event_uuid := uuid_generate_v4();

        IF rec.event_name = 'Create Order' THEN
            -- Insert order object in ORDER table
            INSERT INTO cm_fk_1gb.orders
            SELECT *
            FROM monitoring_base_table.orders o
            WHERE o.o_orderkey = rec.order_id;

            --- Insert corresponding line items
            INSERT INTO cm_fk_1gb.lineitem(L_ORDERKEY,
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
                    LI_LINEITEMKEY ,
                    L_PARTSUPPKEY)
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
                    LI_LINEITEMKEY ,
                    L_PARTSUPPKEY
            FROM monitoring_base_table.lineitem li
            WHERE li.l_orderkey = rec.order_id;

            -- Insert corresponding CreateOrder event
            INSERT INTO cm_fk_1gb.event_CreateOrder(event_id, event_time, eco_orderkey)
            VALUES (event_uuid, rec.event_timestamp, rec.order_id);

        ELSIF rec.event_name = 'Pick Item' THEN
            -- Insert PickItem event
            -- TODO: check whether lineitem id is linenumber or separate id
            INSERT INTO cm_fk_1gb.event_PickItem (event_id, event_time, epi_orderkey, epi_linenumber)
            VALUES (event_uuid, rec.event_timestamp, rec.order_id, rec.li_linenumber);

        ELSIF rec.event_name = 'Wrap Item' THEN
            INSERT INTO cm_fk_1gb.event_WrapItem (event_id, event_time, ewi_orderkey, ewi_linenumber)
            VALUES (event_uuid, rec.event_timestamp, rec.order_id, rec.li_linenumber);

        ELSIF rec.event_name = 'Deliver Items' THEN
            -- Insert delivery if not exists
            INSERT INTO cm_fk_1gb.delivery (d_deliverykey, d_custkey)
            SELECT d_deliverykey, d_custkey
            FROM monitoring_base_table.delivery d
            WHERE d.d_deliverykey = rec.d_deliverykey;

            UPDATE cm_fk_1gb.lineitem cmli
            SET d_deliverykey = rec.d_deliverykey
            FROM monitoring_base_table.lineitem li
            WHERE rec.d_deliverykey = li.l_deliverykey AND li.l_orderkey = cmli.l_orderkey AND li.l_linenumber = cmli.l_linenumber;

            INSERT INTO cm_fk_1gb.event_DeliverItems (event_id, event_time, edi_deliverykey)
            VALUES (event_uuid, rec.event_timestamp, rec.d_deliverykey);
        END IF;


        -- Increment the counter
        counter := counter + 1;
        IF counter >= batch THEN
            COMMIT;
            num_events_inserted := num_events_inserted + batch;

            intermediate_time := NOW();
            SELECT EXTRACT(EPOCH FROM (intermediate_time - start_time)) INTO time_in_seconds;

            INSERT INTO experiments.results(experiment_id, batch_timestamp, time_measured, events_inserted, batch_no)
            VALUES (exp_id, intermediate_time, time_in_seconds, num_events_inserted, batch_number);

            counter := 0; -- Reset the counter after committing
            batch_number := batch_number + 1;
        END IF;
    END LOOP;

    DROP TABLE IF EXISTS events_for_insertion;
END;
$$;



