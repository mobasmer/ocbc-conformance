--SET search_path TO cm_fk_1gb;
CREATE OR REPLACE FUNCTION strip_all_triggers() RETURNS text AS $$ DECLARE
    triggNameRecord RECORD;
    triggTableRecord RECORD;
BEGIN
    FOR triggNameRecord IN select distinct(trigger_name) from information_schema.triggers where trigger_schema = 'cm_fk_1gb' LOOP
        FOR triggTableRecord IN SELECT distinct(event_object_table) from information_schema.triggers where trigger_name = triggNameRecord.trigger_name LOOP
            RAISE NOTICE 'Dropping trigger: % on table: %', triggNameRecord.trigger_name, triggTableRecord.event_object_table;
            EXECUTE 'DROP TRIGGER ' || triggNameRecord.trigger_name || ' ON cm_fk_1gb.' || triggTableRecord.event_object_table || ';';
        END LOOP;
    END LOOP;
    RETURN 'done';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

SELECT strip_all_triggers();

CREATE OR REPLACE FUNCTION util_drop_trg_constraints()
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    r record;
BEGIN
    FOR r IN
        SELECT
            c.conname,
            n.nspname  AS schema_name,
            cls.relname AS table_name
        FROM pg_constraint c
        JOIN pg_class cls      ON cls.oid = c.conrelid
        JOIN pg_namespace n    ON n.oid = cls.relnamespace
        WHERE n.nspname = 'cm_fk_1gb'
          AND c.conname LIKE 'trg%'
    LOOP
        RAISE NOTICE 'Dropping constraint %.%: %',
            r.schema_name, r.table_name, r.conname;

        EXECUTE format(
            'ALTER TABLE %I.%I DROP CONSTRAINT %I',
            r.schema_name,
            r.table_name,
            r.conname
        );
    END LOOP;
END;
$$;

select util_drop_trg_constraints();


DROP TABLE IF EXISTS cm_fk_1gb.response_constraint_status, cm_fk_1gb.response_constraint_definition CASCADE;
TRUNCATE cm_fk_1gb.orders, cm_fk_1gb.delivery, cm_fk_1gb.lineitem,
    cm_fk_1gb.event_createOrder, cm_fk_1gb.event_pickItem,
    cm_fk_1gb.event_wrapitem, cm_fk_1gb.event_deliveritems CASCADE;
TRUNCATE experiments.violation_log;
SELECT pg_advisory_unlock_all();
