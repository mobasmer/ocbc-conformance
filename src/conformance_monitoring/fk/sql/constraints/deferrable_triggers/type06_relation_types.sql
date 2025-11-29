-- Trigger to enforce allowed event-object type combinations in event_object table

--SET search_path TO cm_fk_1gb;
CREATE FUNCTION cm_fk_1gb.check_relations_types() RETURNS event_trigger AS $$
    BEGIN
        INSERT INTO experiments.violation_log(message)
        SELECT FORMAT('Type VI constraint violated: %s and %s are related to each other, which violates OCBC model.', child_table.relname, parent_table.relname)
        FROM
        pg_catalog.pg_constraint fk
        JOIN pg_catalog.pg_class child_table ON fk.conrelid = child_table.oid
        JOIN pg_catalog.pg_namespace child_schema ON child_table.relnamespace = child_schema.oid
        JOIN pg_catalog.pg_class parent_table ON fk.confrelid = parent_table.oid
        JOIN pg_catalog.pg_namespace parent_schema ON parent_table.relnamespace = parent_schema.oid
        WHERE
        fk.contype = 'f' AND child_schema.nspname = 'cm_fk_1gb' AND parent_schema.nspname = 'cm_fk_1gb'
        AND
        CASE
            WHEN child_table.relname = 'event_wrapitem' THEN parent_table.relname != 'lineitem'
            WHEN child_table.relname = 'event_pickitem' THEN parent_table.relname != 'lineitem'
            WHEN child_table.relname = 'event_createorder' THEN parent_table.relname != 'orders'
            WHEN child_table.relname = 'event_deliveritems' THEN parent_table.relname != 'delivery'
            WHEN child_table.relname = 'delivery' THEN parent_table.relname LIKE 'event%' AND parent_table.relname != 'event_deliveritems'
            WHEN child_table.relname = 'order' THEN parent_table.relname LIKE 'event%' AND parent_table.relname != 'event_createorder'
            WHEN child_table.relname = 'lineitem' THEN parent_table.relname LIKE 'event%' AND NOT (parent_table.relname != 'event_wrapitem' OR parent_table.relname != 'event_pickitem')
        END;
    end;
    $$ LANGUAGE plpgsql;

DROP EVENT TRIGGER IF EXISTS evt_check_relation_types;
CREATE EVENT TRIGGER evt_check_relation_types
ON ddl_command_end
WHEN TAG IN ('ALTER TABLE')
EXECUTE FUNCTION cm_fk_1gb.check_relations_types();

-- DROP TRIGGER IF EXISTS trg_check_relation_types ON pg_catalog.pg_constraint;
-- CREATE TRIGGER trg_check_relation_types
-- AFTER INSERT ON pg_catalog.pg_constraint
-- FOR EACH ROW
-- WHEN (NEW.contype = 'f') -- only when foreign keys
-- EXECUTE FUNCTION cm_fk_1gb.check_relations_types();