CREATE OR REPLACE PROCEDURE sort_and_insert(experiment_id INTEGER,
                                            batch INTEGER DEFAULT 1,
                                            num_events INTEGER DEFAULT 10000,
                                            dirty BOOLEAN DEFAULT FALSE)
LANGUAGE plpgsql
AS $$
DECLARE
    rec RECORD;
    counter INTEGER;  -- Counter to track the number of processed events
    event_uuid UUID;  -- Declare a variable to hold the generated UUID
    batch_number INTEGER; -- To track batch numbers
    events_inserted INTEGER;
    start_time TIMESTAMP;
    intermediate_time TIMESTAMP;
    time_in_seconds INT;
    event_cursor REFCURSOR WITH HOLD;
BEGIN
    -- Initialize experiment run
    counter := 0;
    batch_number := 1;

    start_time := NOW();
    INSERT INTO experiments.results
        VALUES (experiment_id, start_time, 0, 0, 0);

    -- Loop through sorted rows from source_table
    -- FOR rec IN event_cursor
    LOOP
        FETCH FORWARD batch FROM event_cursor;
        EXIT WHEN NOT FOUND;
    --LOOP
        -- Insert into destination_table
         -- Generate a new UUID for the event
        event_uuid := uuid_generate_v4();

        -- Insert into event table

        INSERT INTO cm_ocel_1gb.event (ocel_id, ocel_type)
        VALUES (
            event_uuid,
            CASE
                WHEN rec.event_name = 'Create Order' THEN 'CreateOrder'
                WHEN rec.event_name = 'Pick Item' THEN 'PickItem'
                WHEN rec.event_name = 'Wrap Item' THEN 'WrapItem'
                WHEN rec.event_name = 'Deliver Items' THEN 'DeliverItems'
            END
        );

        -- Insert into corresponding event type table
        IF rec.event_name = 'Create Order' THEN
            INSERT INTO cm_ocel_1gb.event_CreateOrder (ocel_id, ocel_time)
            VALUES (event_uuid, rec.event_timestamp);

            -- Insert order object into object table if not exists
            INSERT INTO cm_ocel_1gb.object (ocel_id, object_type)
            VALUES (rec.order_id, 'ORDER')
            ON CONFLICT DO NOTHING;

            -- Insert order object in ORDER table
            INSERT INTO cm_ocel_1gb.orders
            SELECT *
            FROM monitoring_base_table.orders o
            WHERE o.o_orderkey = rec.order_id;

            --- Insert corresponding line items
            INSERT INTO cm_ocel_1gb.object (ocel_id, object_type)
            SELECT li.li_lineitemkey, 'LINEITEM'
            FROM monitoring_base_table.lineitem li
            WHERE li.l_orderkey = rec.order_id;

            INSERT INTO cm_ocel_1gb.lineitem
            SELECT *
            FROM monitoring_base_table.lineitem li
            WHERE li.l_orderkey = rec.order_id;

            -- Insert object_object link between order and line items if not exists
            INSERT INTO cm_ocel_1gb.object_object (source_object_id, target_object_id, qualifier)
            SELECT rec.order_id, li.li_lineitemkey, 'CONTAINS'
            FROM monitoring_base_table.lineitem li
            WHERE li.l_orderkey = rec.order_id;

            -- Insert object_object link between customer and order if not exists
            INSERT INTO cm_ocel_1gb.object_object (source_object_id, target_object_id, qualifier)
            SELECT c.c_custkey, rec.order_id, 'PLACES'
            FROM monitoring_base_table.orders o, monitoring_base_table.customer c
            WHERE o.o_custkey = c.c_custkey AND o.o_orderkey = rec.order_id;

            -- Insert object_object link between line item and product if not exists
            INSERT INTO cm_ocel_1gb.object_object (source_object_id, target_object_id, qualifier)
            SELECT li.l_partsuppkey, li.li_lineitemkey, 'SUPPLIES'
            FROM monitoring_base_table.lineitem li
            WHERE li.l_orderkey = rec.order_id;

            -- Link event to order object
            INSERT INTO cm_ocel_1gb.event_object (ocel_event_id, ocel_object_id, ocel_qualifier)
            VALUES (event_uuid, rec.order_id, 'CREATES');

        ELSIF rec.event_name = 'Pick Item' THEN
            INSERT INTO cm_ocel_1gb.event_PickItem (ocel_id, ocel_time)
            VALUES (event_uuid, rec.event_timestamp);

            -- Link event to lineitem object
            INSERT INTO cm_ocel_1gb.event_object (ocel_event_id, ocel_object_id, ocel_qualifier)
            VALUES (event_uuid, rec.lineitem_id, 'AFFECTS');
        ELSIF rec.event_name = 'Wrap Item' THEN
            INSERT INTO cm_ocel_1gb.event_WrapItem (ocel_id, ocel_time)
            VALUES (event_uuid, rec.event_timestamp);

            -- Link event to lineitem object
            INSERT INTO cm_ocel_1gb.event_object (ocel_event_id, ocel_object_id, ocel_qualifier)
            VALUES (event_uuid, rec.lineitem_id, 'AFFECTS');
        ELSIF rec.event_name = 'Deliver Items' THEN
            INSERT INTO cm_ocel_1gb.event_DeliverItems (ocel_id, ocel_time)
            VALUES (event_uuid, rec.event_timestamp);

            -- Insert delivery object if not exists
            INSERT INTO cm_ocel_1gb.object (ocel_id, object_type)
            VALUES (rec.d_deliverykey, 'DELIVERY')
            ON CONFLICT DO NOTHING;

            -- Link delivery object to corresponding line items
            INSERT INTO cm_ocel_1gb.object_object (source_object_id, target_object_id, qualifier)
            SELECT rec.d_deliverykey, li.li_lineitemkey, 'DELIVERS'
            FROM monitoring_base_table.lineitem li
            WHERE li.l_deliverykey = rec.d_deliverykey;

            -- Insert object_object link between delivery and customer if not exists
            INSERT INTO cm_ocel_1gb.object_object (source_object_id, target_object_id, qualifier)
            SELECT d.d_custkey, rec.d_deliverykey, 'RECEIVES'
            FROM monitoring_base_table.delivery d
            WHERE rec.d_deliverykey = d.d_deliverykey;

            -- Link event to delivery object
            INSERT INTO cm_ocel_1gb.event_object (ocel_event_id, ocel_object_id, ocel_qualifier)
            VALUES (event_uuid, rec.d_deliverykey, 'CREATES');
        END IF;

        -- Increment the counter
        counter := counter + 1;
        IF counter >= batch THEN
            COMMIT;
            events_inserted := batch_number * batch;

            intermediate_time := NOW();
            SELECT EXTRACT(EPOCH FROM (intermediate_time - start_time)) INTO time_in_seconds;

            INSERT INTO experiments.results(experiment_id, batch_timestamp, time_measured, events_inserted, batch_no)
            VALUES (experiment_id, intermediate_time, time_in_seconds, events_inserted, batch_no);

            counter := 0; -- Reset the counter after committing
            batch_number := batch_number + 1;
        END IF;
    END LOOP;

    CLOSE event_cursor;
END;
$$;



