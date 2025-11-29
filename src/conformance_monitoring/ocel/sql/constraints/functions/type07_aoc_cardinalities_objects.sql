-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

-- can only change upon insertion of new events - so check whenever inserting new event-object relations
-- and do both AOC directions at once

--SET search_path TO cm_ocel_1gb;
-- grant usage on schema cm_ocel_1gb to public;
-- Trigger function to enforce cardinalities on event_object
CREATE OR REPLACE FUNCTION cm_ocel_1gb.bulk_check_aoc_cardinalities_objects() RETURNS void AS $$
DECLARE
    violation RECORD;
BEGIN

    --FOR violation IN
        INSERT INTO experiments.violation_log(message)
        SELECT FORMAT('AOC constraint violated for object ID %s of type %s with event of type %s: count = %s',
                     o.ocel_id, o.object_type, e.ocel_type, COUNT(DISTINCT e.ocel_id))
        FROM object o
            LEFT JOIN event_object eo ON eo.ocel_object_id = o.ocel_id
            LEFT JOIN event e ON eo.ocel_event_id = e.ocel_id
        GROUP by o.ocel_id, o.object_type, e.ocel_type
        HAVING
            CASE
                WHEN o.object_type = 'ORDER' AND e.ocel_type = 'CreateOrder' THEN COUNT(DISTINCT e.ocel_id) <> 1
                WHEN o.object_type = 'LINEITEM' AND e.ocel_type = 'WrapItem' THEN COUNT(DISTINCT e.ocel_id) > 1
                WHEN o.object_type = 'LINEITEM' AND e.ocel_type = 'PickItem' THEN COUNT(DISTINCT e.ocel_id) > 1
                WHEN o.object_type = 'DELIVERY' AND e.ocel_type = 'DeliverItems' THEN COUNT(DISTINCT e.ocel_id) <> 1
                ELSE FALSE END;
    --LOOP
    --    RAISE NOTICE 'AOC constraint violated for object ID % of type % with event of type %: count = %',
    --                 violation.ocel_id, violation.o_object_type, violation.e_ocel_type,
    --                 violation.count;
    --END LOOP;

END;
$$ LANGUAGE plpgsql;



