-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

-- can only change upon insertion of new events - so check whenever inserting new event-object relations
-- and do both AOC directions at once

-- Todo: what to do about non-existent relations? if we have eventually, we would always have 0..1 or 0..n, so no need to check for that?
--     and if we have always, we could immediately check at the insertion of the event or object, but that would not be very efficient

-- Todo - BUT! - NOT NULL would always throw an error, so if we only want to observe whether it is conforming but not enforcing it
    -- we need to use trigger on event tables as well and have to remove NOT NULL.

-- cases for (objects):(events)
-- assumption: whenever 1:.. , we store the relation as FK in the event table
-- In case of 1: *always* 1
    -- Events: FK + NOT NULL
    -- Object: Need to check for each individual object?
-- In case of 1: *eventually* 1
    -- Events: FK + NOT NULL
    -- Object: No need to check (or only in the "end")
-- In case of 1: *always* N
    -- Events: FK + NOT NULL
    -- Object: Need to check for each individual object?
-- In case of 1: *eventually* N
    -- Events: FK + NOT NULL
    -- Object: No need to check (or only in the "end")
-- In case of N: *always* 1
    -- Object: Store FK to event in object as FK + NOT NULL
    -- Junction Table (as we would want to separate between event and object still?)
    -- Events: Check that at least related to one event
-- In case of N: *eventually* 1
    -- Object: Store FK to event in object as FK
    -- Junction Table (as we would want to separate between event and object still?)
    -- Events: Check that at least related to one object
-- In case of N: *always* M
    -- Junction Table (as we would want to separate between event and object still?)
    -- Events: Check that at least related to one object
-- In case of N: *eventually* M
    -- Junction Table (as we would want to separate between event and object still?)
    -- Events: Check that at least related to one object

-- We have:
-- ORDER 1 : always 1 Create Order
-- ITEM 1 : eventually 1 Pick Item
-- ITEM 1 : eventually 1 Wrap Item
-- DELIVERY 1 : always 1 Deliver Items

--SET search_path TO cm_fk_1gb;

-- Trigger function to enforce cardinalities on event_object
CREATE OR REPLACE FUNCTION report_aoc_cardinality_violation_orders() RETURNS TRIGGER AS $$
BEGIN
    IF ((SELECT COUNT(*) FROM cm_fk_1gb.event_createorder eco WHERE NEW.o_orderkey = eco.eco_orderkey) <> 1) THEN
        INSERT INTO experiments.violation_log(message)
        VALUES(FORMAT('Object %s of type Order is not linked to exactly one event of type Create Order', NEW.o_orderkey));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger function to enforce cardinalities on event_object
CREATE OR REPLACE FUNCTION report_aoc_cardinality_violation_delivery() RETURNS TRIGGER AS $$
BEGIN
    IF ((SELECT COUNT(*) FROM cm_fk_1gb.event_deliveritems edi WHERE NEW.d_deliverykey = edi.edi_deliverykey) <> 1) THEN
        INSERT INTO experiments.violation_log(message)
        VALUES(FORMAT('Object %s of type Delivery is not linked to exactly one event of type Deliver Items', NEW.d_deliverykey));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on delivery for deliver item
DROP TRIGGER IF EXISTS trg_check_edi_delivery_cardinalities ON cm_fk_1gb.delivery;
CREATE CONSTRAINT TRIGGER trg_check_edi_delivery_cardinalities
AFTER INSERT ON ocbc.cm_fk_1gb.delivery
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION report_aoc_cardinality_violation_delivery();

-- Create the trigger on order for create order
DROP TRIGGER IF EXISTS trg_check_eco_order_cardinalities ON cm_fk_1gb.orders;
CREATE CONSTRAINT TRIGGER trg_check_eco_order_cardinalities
AFTER INSERT ON ocbc.cm_fk_1gb.orders
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION report_aoc_cardinality_violation_orders();
