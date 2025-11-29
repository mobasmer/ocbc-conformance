-- Trigger to enforce allowed event-object type combinations in event_object table
--SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE FUNCTION cm_ocel_1gb.bulk_check_event_object_relation()
RETURNS void AS $$
DECLARE
    violation RECORD;
BEGIN
    --FOR violation IN SELECT e.ocel_type AS event_type, o.object_type AS object_type
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('Invalid event-object type combination detected: %s - %s', e.ocel_type, o.object_type)
    FROM event_object neo JOIN object o ON neo.ocel_object_id = o.ocel_id
        --FROM ocbc.cm_ocel_1gb.event_object eo JOIN object o ON eo.ocel_object_id = o.ocel_id
                             JOIN event e ON neo.ocel_event_id = e.ocel_id
        WHERE (e.ocel_type, o.object_type) NOT IN (
            ('CreateOrder', 'ORDER'),
            ('PickItem', 'LINEITEM'),
            ('WrapItem', 'LINEITEM'),
            ('DeliverItems', 'DELIVERY')
        );

    --LOOP
    --    RAISE NOTICE 'Invalid event-object type combination detected: % - %', violation.event_type, violation.object_type;
    -- END LOOP
END;
$$ LANGUAGE plpgsql;

