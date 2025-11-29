SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE FUNCTION strip_all_triggers() RETURNS text AS $$ DECLARE
    triggNameRecord RECORD;
    triggTableRecord RECORD;
BEGIN
    FOR triggNameRecord IN SELECT tgname, relname
                   FROM pg_trigger
                            JOIN pg_class ON pg_trigger.tgrelid = pg_class.oid
                            JOIN pg_namespace ON pg_class.relnamespace = pg_namespace.oid
                   WHERE pg_namespace.nspname = 'cm_ocel_1gb'
                     AND NOT pg_trigger.tgisinternal LOOP
        RAISE NOTICE 'Dropping trigger: % on table: %', triggNameRecord.tgname, triggTableRecord.relname;
            EXECUTE 'DROP TRIGGER ' || triggNameRecord.tgname || ' ON cm_ocel_1gb.' || triggNameRecord.relname || ';';
        END LOOP;

    FOR triggTableRecord IN SELECT CASE prokind
                              WHEN 'f' THEN 'FUNCTION'
                              WHEN 'p' THEN 'PROCEDURE'
                              WHEN 'w' THEN 'FUNCTION' -- window function (rarely applicable)
                       -- ELSE NULL              -- not possible in pg 11
                              END                                   AS drop_type,
                          n.nspname,
                          p.proname,
                          pg_get_function_identity_arguments(p.oid) as func_args
                   FROM pg_proc p
                            JOIN pg_namespace n ON n.oid = p.pronamespace
                   WHERE n.nspname = 'cm_ocel_1gb' -- schema name here!
                     AND prokind = ANY ('{f,p,w}')
                     AND p.proname NOT LIKE 'uuid%%'
                     AND n.nspname NOT IN ('pg_catalog', 'information_schema')
    LOOP
        EXECUTE 'DROP ' || triggTableRecord.drop_type ||' cm_ocel_1gb.' || triggTableRecord.proname || ' CASCADE;';
    END LOOP;
    RETURN 'done';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

SELECT strip_all_triggers();

DROP TRIGGER IF EXISTS trg_prevent_object_type_update_or_delete ON cm_ocel_1gb.OBJECT;

TRUNCATE TABLE cm_ocel_1gb.lineitem, cm_ocel_1gb.orders, cm_ocel_1gb.delivery;
TRUNCATE cm_ocel_1gb.event_object, cm_ocel_1gb.object_object;

TRUNCATE cm_ocel_1gb.response_constraint_status, cm_ocel_1gb.response_constraint_definition;
TRUNCATE experiments.violation_log;

DELETE FROM cm_ocel_1gb.object WHERE object_type IN ('ORDER', 'LINEITEM', 'DELIVERY');
TRUNCATE cm_ocel_1gb.event, cm_ocel_1gb.event_CreateOrder, cm_ocel_1gb.event_PickItem,
          cm_ocel_1gb.event_WrapItem, cm_ocel_1gb.event_DeliverItems CASCADE;

SELECT pg_advisory_unlock_all();
