-- Trigger function to prevent updates to object_type and deletions from OBJECT
SET search_path TO cm_fk_1gb;

-- TODO: How to realize that in Fully FK setting? As everything is modelled in tables?
-- Esp. with respect to changing the object type of an existing object? How could we detect that?
-- Change of object type would always mean deletion of old object and creation of new object in Fully FK setting?
-- So we can prevent deletion of objects to prevent changing object types.
-- Only case we cannot prevent is having an object included in multiple tables representing different types
-- unless we assume ID to be really unique across all tables and thus checking for that.

CREATE OR REPLACE FUNCTION cm_fk_1gb.prevent_object_delete()
RETURNS trigger AS $$
DECLARE
    object_type varchar;
BEGIN
    object_type := tg_argv[0];
    IF (TG_OP = 'DELETE') THEN
        INSERT INTO experiments.violation_log(message)
        VALUES(FORMAT('Deletion from table representing object type %s is not allowed.', object_type));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_prevent_order_delete ON cm_fk_1gb.orders;
CREATE CONSTRAINT TRIGGER trg_prevent_order_delete
AFTER DELETE ON cm_fk_1gb.orders
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION cm_fk_1gb.prevent_object_delete();

DROP TRIGGER IF EXISTS trg_prevent_lineitem_delete ON cm_fk_1gb.lineitem;
CREATE CONSTRAINT TRIGGER trg_prevent_lineitem_delete
AFTER DELETE ON cm_fk_1gb.lineitem
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION cm_fk_1gb.prevent_object_delete();

DROP TRIGGER IF EXISTS trg_prevent_delivery_delete ON cm_fk_1gb.delivery;
CREATE CONSTRAINT TRIGGER trg_prevent_delivery_delete
AFTER DELETE ON cm_fk_1gb.delivery
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION cm_fk_1gb.prevent_object_delete();

