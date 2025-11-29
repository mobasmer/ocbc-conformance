CREATE FUNCTION check_constraint_functions(active_constraint text)
RETURNS void AS $$
    BEGIN
        IF active_constraint = 'type01'
            THEN PERFORM cm_fk_1gb.bulk_check_object_object_cardinality();
        ELSIF active_constraint = 'type06'
            THEN PERFORM cm_fk_1gb.bulk_check_relations_types();
        ELSIF active_constraint = 'type07'
            THEN PERFORM cm_fk_1gb.bulk_check_aoc_cardinalities_objects();
        --ELSIF active_constraint = 'type08'
        --    THEN PERFORM cm_fk_1gb.bulk_check_aoc_cardinalities_activities();
        ELSIF active_constraint = 'type09'
            THEN PERFORM cm_fk_1gb.run_behavioral_constraints();
        ELSIF active_constraint = 'all' THEN
            PERFORM cm_fk_1gb.bulk_check_object_object_cardinality();
            PERFORM cm_fk_1gb.bulk_check_relations_types();
            PERFORM cm_fk_1gb.bulk_check_aoc_cardinalities_objects();
        --    PERFORM cm_fk_1gb.bulk_check_aoc_cardinalities_activities();
            PERFORM cm_fk_1gb.run_behavioral_constraints();
        END IF;
    END;
$$ LANGUAGE plpgsql;