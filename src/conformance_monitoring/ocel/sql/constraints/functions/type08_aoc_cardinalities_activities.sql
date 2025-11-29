-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

-- can only change upon insertion of new events - so check whenever inserting new event-object relations
-- and do both AOC directions at once

--SET search_path TO cm_ocel_1gb;
-- grant usage on schema cm_ocel_1gb to public;

-- Trigger function to enforce cardinalities on event_object
CREATE OR REPLACE FUNCTION cm_ocel_1gb.bulk_check_aoc_cardinalities_activities() RETURNS void AS
$$
DECLARE
    violation RECORD;
BEGIN
    --FOR violation IN SELECT e.ocel_id, e.ocel_type AS e_ocel_type, o.object_type AS o_object_type, COUNT(DISTINCT o.ocel_id) AS count
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('AOC constraint violated for event ID %s of type %s with object type %s: count = %s',
                  e.ocel_id, e.ocel_type, o.object_type, COUNT(DISTINCT o.ocel_id))
    FROM event e
             LEFT JOIN event_object eo ON eo.ocel_event_id = e.ocel_id
             LEFT JOIN object o ON eo.ocel_object_id = o.ocel_id
    GROUP by e.ocel_id, e.ocel_type, o.object_type
    HAVING CASE
               WHEN o.object_type = 'ORDER' AND e.ocel_type = 'CreateOrder' THEN COUNT(DISTINCT o.ocel_id) <> 1
               WHEN o.object_type = 'LINEITEM' AND e.ocel_type = 'WrapItem' THEN COUNT(DISTINCT o.ocel_id) <> 1
               WHEN o.object_type = 'LINEITEM' AND e.ocel_type = 'PickItem' THEN COUNT(DISTINCT o.ocel_id) <> 1
               WHEN o.object_type = 'DELIVERY' AND e.ocel_type = 'DeliverItems' THEN COUNT(DISTINCT o.ocel_id) <> 1
               ELSE FALSE END
    --LOOP
    --    RAISE NOTICE 'AOC constraint violated for event ID % of type % with object type %: count = %',
    --                 violation.ocel_id, violation.e_ocel_type, violation.o_object_type,
    --                violation.count;
    --END LOOP
    ; END;
$$ LANGUAGE plpgsql;



