-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

-- can only change upon insertion of new events - so check whenever inserting new event-object relations
-- and do both AOC directions at once

--SET search_path TO cm_ocel_1gb;
-- grant usage on schema cm_ocel_1gb to public;

-- Trigger function to enforce cardinalities on event_object
CREATE OR REPLACE FUNCTION cm_ocel_1gb.bulk_check_aoc_cardinalities_activities() RETURNS TRIGGER AS $$
BEGIN
        -- Check upon insertion of events whether cardinality holds true?
        -- If we only check newly inserted relations, we will potentially miss events not related to any objects
        -- If we check upon insertion of events, we will see incomplete states as we cannot wait until the end of the transaction!
        -- Thus - applying assumption that only cardinalities for events of type of newly inserted events changed -> checking for them.
        --          But: assumes regular insertion of eo_relations? Without, no conflicts would be detected?
        INSERT INTO experiments.violation_log(message)
        WITH new_types AS
            (
               SELECT DISTINCT e2.ocel_type
               FROM new_eo_relations neo2
                    JOIN event e2 ON neo2.ocel_event_id = e2.ocel_id
            )
        SELECT FORMAT('AOC constraint violated for event ID %s of type %s with object type %s: count = %s',
                     e.ocel_id, e.ocel_type, o.object_type, COUNT(DISTINCT o.ocel_id) )
        FROM event e
            LEFT JOIN event_object eo ON eo.ocel_event_id = e.ocel_id
            LEFT JOIN object o ON eo.ocel_object_id = o.ocel_id
        WHERE e.ocel_type IN (SELECT * FROM new_types)
        GROUP by e.ocel_id, e.ocel_type, o.object_type
        HAVING
            CASE
                WHEN o.object_type = 'ORDER' AND e.ocel_type = 'CreateOrder' THEN COUNT(DISTINCT o.ocel_id) <> 1
                WHEN o.object_type = 'LINEITEM' AND e.ocel_type = 'WrapItem' THEN COUNT(DISTINCT o.ocel_id) <> 1
                WHEN o.object_type = 'LINEITEM' AND e.ocel_type = 'PickItem' THEN COUNT(DISTINCT o.ocel_id) <> 1
                WHEN o.object_type = 'DELIVERY' AND e.ocel_type = 'DeliverItems' THEN COUNT(DISTINCT o.ocel_id) <> 1
                ELSE FALSE END;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on event_object
DROP TRIGGER IF EXISTS trg_check_aoc_cardinalities_activities ON cm_ocel_1gb.event_object;
CREATE TRIGGER trg_check_aoc_cardinalities_activities
AFTER INSERT ON event_object
REFERENCING NEW TABLE AS new_eo_relations
FOR EACH STATEMENT
EXECUTE FUNCTION cm_ocel_1gb.bulk_check_aoc_cardinalities_activities();
