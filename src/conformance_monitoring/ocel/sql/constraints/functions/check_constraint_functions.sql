CREATE FUNCTION cm_ocel_1gb.check_constraint_functions(active_constraint text)
RETURNS void AS $$
    BEGIN
        IF active_constraint = 'type01'
            THEN PERFORM cm_ocel_1gb.bulk_check_object_object_cardinality();
        ELSIF active_constraint = 'type06'
            THEN PERFORM cm_ocel_1gb.bulk_check_event_object_relation();
        ELSIF active_constraint = 'type07'
            THEN PERFORM cm_ocel_1gb.bulk_check_aoc_cardinalities_objects();
        ELSIF active_constraint = 'type08'
            THEN PERFORM cm_ocel_1gb.bulk_check_aoc_cardinalities_activities();
        ELSIF active_constraint = 'type09'
            THEN PERFORM cm_ocel_1gb.run_behavioral_constraints();
        ELSIF active_constraint = 'all' THEN
            PERFORM cm_ocel_1gb.bulk_check_object_object_cardinality();
            PERFORM cm_ocel_1gb.bulk_check_event_object_relation();
            PERFORM cm_ocel_1gb.bulk_check_aoc_cardinalities_objects();
            PERFORM cm_ocel_1gb.bulk_check_aoc_cardinalities_activities();
            PERFORM cm_ocel_1gb.run_behavioral_constraints();
        END IF;
    END;
$$ LANGUAGE plpgsql;