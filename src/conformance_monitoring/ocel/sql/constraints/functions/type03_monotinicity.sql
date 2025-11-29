-- Trigger function to prevent updates to object_type and deletions from OBJECT
--SET search_path TO cm_ocel_1gb;
--grant usage on schema cm_ocel_1gb to public;

CREATE OR REPLACE FUNCTION cm_ocel_1gb.prevent_object_type_update_or_delete()
RETURNS trigger AS $$
BEGIN

    IF (TG_OP = 'DELETE') THEN
        INSERT INTO experiments.violation_log(message)
            VALUES('Deletion from OBJECT table is not allowed.');
    END IF;

    IF (TG_OP = 'UPDATE' AND NEW.object_type IS DISTINCT FROM OLD.object_type) THEN
        INSERT INTO experiments.violation_log(message)
            VALUES('Updating object_type in OBJECT table is not allowed.');
    END IF;

    RETURN OLD;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_prevent_object_type_update_or_delete ON cm_ocel_1gb.OBJECT;
CREATE TRIGGER trg_prevent_object_type_update_or_delete
BEFORE UPDATE OR DELETE ON cm_ocel_1gb.OBJECT
FOR EACH STATEMENT EXECUTE FUNCTION cm_ocel_1gb.prevent_object_type_update_or_delete();
