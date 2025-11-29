-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

-- can only change upon insertion of new events - so check whenever inserting new event-object relations
-- and do both AOC directions at once

-- Todo: what to do about non-existent relations? if we have eventually, we would always have 0..1 or 0..n, so no need to check for that?
--     and if we have always, we could immediately check at the insertion of the event or object, but that would not be very efficient
--SET search_path TO cm_ocel_1gb;
-- grant usage on schema cm_ocel_1gb to public;

-- Trigger function to enforce cardinalities on event_object
CREATE OR REPLACE FUNCTION cm_ocel_1gb.check_aoc_cardinalities() RETURNS TRIGGER AS $$
DECLARE
    obj_type VARCHAR(50);
    evt_type VARCHAR(50);
    cnt INTEGER;
BEGIN
    -- Get object type
    SELECT object_type INTO obj_type FROM object WHERE ocel_id = NEW.ocel_object_id;
    -- Get event type
    SELECT ocel_type INTO evt_type FROM event WHERE ocel_id = NEW.ocel_event_id;

    -- 1:1 Order <-> CreateOrder
    IF obj_type = 'ORDER' AND evt_type = 'CreateOrder' THEN
        -- Check if this order is already linked to a CreateOrder event
        SELECT COUNT(DISTINCT e.ocel_id) INTO cnt FROM event_object eo
            LEFT JOIN event e ON eo.ocel_event_id = e.ocel_id
            WHERE eo.ocel_object_id = NEW.ocel_object_id AND e.ocel_type = 'CreateOrder';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('ORDER %s already linked to a CreateOrder event.', NEW.ocel_object_id));
            RETURN NULL;
        END IF;
        -- Check if this CreateOrder event is already linked to an ORDER
        SELECT COUNT(DISTINCT o.ocel_id) INTO cnt FROM event_object eo
            LEFT JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_event_id AND o.object_type = 'ORDER';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('CreateOrder event %s already linked to an ORDER.', NEW.ocel_event_id));
            RETURN NULL;
        END IF;
    END IF;

    -- 1:0..1 LineItem <-> WrapItem
    IF obj_type = 'LINEITEM' AND evt_type = 'WrapItem' THEN
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN event e ON eo.ocel_event_id = e.ocel_id
            WHERE eo.ocel_object_id = NEW.ocel_object_id AND e.ocel_type = 'WrapItem';
        IF cnt > 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('LINEITEM %s already linked to a WrapItem event.', NEW.ocel_object_id));
            RETURN NULL;
        END IF;

        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_event_id AND o.object_type = 'LINEITEM';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('WrapItem event %s already linked to an LINEITEM.', NEW.ocel_event_id));
            RETURN NULL;
        END IF;
    END IF;

    -- 1:0..1 LineItem <-> PickItem
    IF obj_type = 'LINEITEM' AND evt_type = 'PickItem' THEN
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN event e ON eo.ocel_event_id = e.ocel_id
            WHERE eo.ocel_object_id = NEW.ocel_object_id AND e.ocel_type = 'PickItem';
        IF cnt > 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('LINEITEM %s already linked to a PickItem event.', NEW.ocel_object_id));
            RETURN NULL;
        END IF;

        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_event_id AND o.object_type = 'LINEITEM';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('PickItem event %s already linked to an LINEITEM.', NEW.ocel_event_id));
            RETURN NULL;
        END IF;
    END IF;

    -- 1:1 Delivery <-> DeliverItems
    IF obj_type = 'DELIVERY' AND evt_type = 'DeliverItems' THEN
        -- Check if this delivery is already linked to a DeliverItems event
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN event e ON eo.ocel_event_id = e.ocel_id
            WHERE eo.ocel_object_id = NEW.ocel_object_id AND e.ocel_type = 'DeliverItems';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('DELIVERY %s already linked to a DeliverItems event.', NEW.ocel_object_id));
            RETURN NULL;
        END IF;
        -- Check if this DeliverItems event is already linked to a DELIVERY
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_event_id AND o.object_type = 'DELIVERY';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('DeliverItems event %s already linked to a DELIVERY.', NEW.ocel_event_id));
            RETURN NULL;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on event_object
DROP TRIGGER IF EXISTS trg_check_aoc_cardinalities ON cm_ocel_1gb.event_object;
CREATE CONSTRAINT TRIGGER trg_check_aoc_cardinalities
AFTER INSERT ON cm_ocel_1gb.event_object
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION cm_ocel_1gb.check_aoc_cardinalities();

-- Trigger function to enforce cardinalities on event
CREATE OR REPLACE FUNCTION cm_ocel_1gb.check_aoc_cardinalities_for_events() RETURNS TRIGGER AS $$
DECLARE
    obj_type VARCHAR(50);
    evt_type VARCHAR(50);
    cnt INTEGER;
BEGIN
    -- 1:1 Order <-> CreateOrder
    IF NEW.ocel_type = 'CreateOrder' THEN
        -- Check if this CreateOrder event is linked to an ORDER
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_id AND o.object_type = 'ORDER';
        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('CreateOrder event %s is not linked to an ORDER.', NEW.ocel_id));
            RETURN NULL;
        END IF;
    END IF;

    -- 1:0..1 LineItem <-> WrapItem
    IF NEW.ocel_type = 'WrapItem' THEN
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_id AND o.object_type = 'LINEITEM';
        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('WrapItem event %s is not linked to a LINEITEM.', NEW.ocel_id));
            RETURN NULL;
        END IF;
    END IF;

    -- 1:0..1 LineItem <-> PickItem
    IF NEW.ocel_type = 'PickItem' THEN
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_id AND o.object_type = 'LINEITEM';
        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('PickItem event %s is not linked to a LINEITEM.', NEW.ocel_id));
            RETURN NULL;
        END IF;
    END IF;

    -- 1:1 Delivery <-> DeliverItems
    IF NEW.ocel_type = 'DeliverItems' THEN
        -- Check if this DeliverItems event is already linked to a DELIVERY
        SELECT COUNT(*) INTO cnt FROM event_object eo
            JOIN object o ON eo.ocel_object_id = o.ocel_id
            WHERE eo.ocel_event_id = NEW.ocel_id AND o.object_type = 'DELIVERY';
        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log(message)
            VALUES(FORMAT('DeliverItems event %s is not linked to a DELIVERY.', NEW.ocel_id));
            RETURN NULL;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on event
DROP TRIGGER IF EXISTS trg_check_aoc_cardinalities_events ON cm_ocel_1gb.event;
CREATE CONSTRAINT TRIGGER trg_check_aoc_cardinalities_events
AFTER INSERT ON cm_ocel_1gb.event
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION cm_ocel_1gb.check_aoc_cardinalities_for_events();