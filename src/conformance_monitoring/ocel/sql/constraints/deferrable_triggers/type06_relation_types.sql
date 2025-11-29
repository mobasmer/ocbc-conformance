-- Trigger to enforce allowed event-object type combinations in event_object table
--SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE FUNCTION cm_ocel_1gb.check_event_object_relation()
RETURNS trigger AS $$
DECLARE
    event_type VARCHAR(50);
    eo_object_type VARCHAR(50);
BEGIN
    -- Get event type
    SELECT ocel_type INTO event_type FROM cm_ocel_1gb.event WHERE ocel_id = NEW.ocel_event_id;
    -- Get object type
    SELECT object_type INTO eo_object_type FROM cm_ocel_1gb.object WHERE ocel_id = NEW.ocel_object_id;

    IF (event_type, eo_object_type) IN (('CreateOrder', 'ORDER'), ('PickItem', 'LINEITEM'), ('WrapItem', 'LINEITEM'), ('DeliverItems', 'DELIVERY') ) THEN
        RETURN NEW;
    ELSE
        INSERT INTO experiments.violation_log(message)
        VALUES(FORMAT('Invalid event-object type combination: %s - %s', event_type, eo_object_type));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_event_object_relation ON cm_ocel_1gb.event_object;
CREATE CONSTRAINT TRIGGER trg_check_event_object_relation
AFTER INSERT ON cm_ocel_1gb.event_object
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION cm_ocel_1gb.check_event_object_relation();
