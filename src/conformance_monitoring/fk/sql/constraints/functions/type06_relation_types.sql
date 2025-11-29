-- Trigger to enforce allowed event-object type combinations in event_object table

--SET search_path TO cm_fk_1gb;
-- TODO: how to realize that in FK setting? Should be covered through schema modeling?
-- could only statically checked that FKs are only established between tables representing allowed types
-- but dynamic checks for changing types are not applicable in FK setting?
-- or rather: hard to check as we cannot preclude misuse of columns to refer to other tables
-- ... do we need to check ALTER TABLE statements? Not possible with triggers?
--
CREATE FUNCTION bulk_check_relations_types() RETURNS void AS $$
    BEGIN
        INSERT INTO experiments.violation_log(message)
        SELECT FORMAT('Type VI constraint violated: %s and %s are related each other which violates OCBC model.', child_table.relname, parent_table.relname)
        FROM
        pg_constraint fk
        JOIN pg_class child_table ON fk.conrelid = child_table.oid
        JOIN pg_namespace child_schema ON child_table.relnamespace = child_schema.oid
        JOIN pg_class parent_table ON fk.confrelid = parent_table.oid
        JOIN pg_namespace parent_schema ON parent_table.relnamespace = parent_schema.oid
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