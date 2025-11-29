-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

-- can only change upon insertion of new events - so check whenever inserting new event-object relations
-- and do both AOC directions at once

--SET search_path TO cm_ocel_1gb;
-- grant usage on schema cm_ocel_1gb to public;

-- Trigger function to enforce cardinalities on event_object


-- TODO: Covered through NOT NULL conditions



