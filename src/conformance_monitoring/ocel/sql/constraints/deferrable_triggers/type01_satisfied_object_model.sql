-- Todo: Reconsider whether it is better to somehow execute check after each event or after each object-object relation insertion
    -- but when only doing it after object-object relation insertion, it is not possible to check 1..N or 1..1 cardinality constraints
    -- as we do not check for non-existence.
-- Todo: also check if validity/fulfillment of object model is checked before or after an event ... otherwise use BEFORE INSERT trigger on event table
-- Todo: Check difference between different functions/triggers defined here

-- Trigger function to enforce cardinality constraints on object-object relations
--SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE FUNCTION cm_ocel_1gb.check_object_object_cardinality() RETURNS trigger AS $$
DECLARE
    src_type VARCHAR(50);
    tgt_type VARCHAR(50);
    oo_qualifier VARCHAR(50);
    cnt INTEGER;
BEGIN
    -- Get types
    SELECT object_type INTO src_type FROM cm_ocel_1gb.object WHERE ocel_id = NEW.source_object_id;
    SELECT object_type INTO tgt_type FROM cm_ocel_1gb.object WHERE ocel_id = NEW.target_object_id;
    oo_qualifier := NEW.qualifier;

    -- Check if source and target object types are valid
    IF (src_type, tgt_type) NOT IN (
        ('ORDER', 'LINEITEM'),
        ('CUSTOMER', 'ORDER'),
        ('DELIVERY', 'LINEITEM'),
        ('PARTSUPP', 'LINEITEM'),
        ('CUSTOMER', 'DELIVERY')
    ) THEN
        INSERT INTO experiments.violation_log (message) VALUES (
            FORMAT('Invalid object-object relation: %s -> %s with qualifier %s', src_type, tgt_type, oo_qualifier)
        );
    END IF;

    -- Check cardinality constraints
    -- 1. Every order has one or more line items
    -- have already checked that order has at least one line item when inserting the order itself
    -- as it is 1..n cardinality and we only assume insertions, not necessary to check again
    -- IF src_type = 'ORDER' AND tgt_type = 'LINEITEM' AND qualifier = 'CONTAINS' THEN
    --    SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object WHERE source_object_id = NEW.source_object_id AND qualifier = 'contains';
    --    IF cnt = 0 THEN
    --        RAISE NOTICE 'Order must have at least one line item.';
    --    END IF;
    -- END IF;

    -- 2. Every line item has exactly one order
    IF src_type = 'ORDER' AND tgt_type = 'LINEITEM' AND oo_qualifier = 'CONTAINS' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object oo WHERE oo.target_object_id = NEW.target_object_id AND oo.qualifier = 'CONTAINS';

        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log (message) VALUES (
                FORMAT('Lineitem %s belongs to no order.', NEW.target_object_id)
            );
        END IF;

        IF cnt > 1 THEN
            INSERT INTO experiments.violation_log (message) VALUES (
                FORMAT('Lineitem %s belongs to more than one order. (count: %s)', NEW.target_object_id, cnt)
            );
        END IF;
    END IF;

    -- 3. Every order has exactly one customer
    IF src_type = 'CUSTOMER' AND tgt_type = 'ORDER' AND oo_qualifier = 'PLACES' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object WHERE target_object_id = NEW.target_object_id AND qualifier = 'PLACES';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Order %s must refer to exactly one customer. (count: %s)', NEW.target_object_id, cnt));
        END IF;
    END IF;

    -- 5. Every line item is connected to zero or one delivery
    IF src_type = 'DELIVERY' AND tgt_type = 'LINEITEM' AND oo_qualifier = 'DELIVERS' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object WHERE target_object_id = NEW.target_object_id AND qualifier = 'DELIVERS';
        IF cnt > 1 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Lineitem %s can be delivered at most once. (count: %s)', NEW.target_object_id, cnt));
        END IF;
    END IF;

    -- have already checked that delivery has at least one line item when inserting the delivery itself
    -- as it is 1..n cardinality and we only assume insertions, not necessary to check again
    -- 6. Every delivery contains one or more line items
    -- IF src_type = 'DELIVERY' AND tgt_type = 'LINEITEM' AND qualifier = 'DELIVERS' THEN
    --   SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object WHERE source_object_id = NEW.source_object_id AND qualifier = 'delivers';
    --    IF cnt = 0 THEN
    --       RAISE NOTICE 'Delivery must contain at least one lineitem.';
    --    END IF;
    -- END IF;

    -- 7. Every line item refers to exactly one partsupp
    IF src_type = 'PARTSUPP' AND tgt_type = 'LINEITEM' AND oo_qualifier = 'SUPPLIES' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object WHERE target_object_id = NEW.target_object_id AND qualifier = 'SUPPLIES';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Lineitem %s must refer to exactly one partsupp. (count: %s)', NEW.target_object_id, cnt));
        END IF;
    END IF;

    -- 9. Every delivery refers to exactly one customer
    IF src_type = 'CUSTOMER' AND tgt_type = 'DELIVERY' AND oo_qualifier = 'RECEIVES' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object WHERE target_object_id = NEW.target_object_id AND qualifier = 'RECEIVES';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Delivery %s must refer to exactly one customer. (count: %s)', NEW.target_object_id, cnt));
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_object_object_cardinality ON cm_ocel_1gb.object_object;
CREATE CONSTRAINT TRIGGER trg_check_object_object_cardinality
AFTER INSERT ON cm_ocel_1gb.object_object
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION cm_ocel_1gb.check_object_object_cardinality();

-- Trigger function to enforce cardinality constraints on object relations
CREATE OR REPLACE FUNCTION cm_ocel_1gb.check_object_cardinality() RETURNS trigger AS $$
DECLARE
    obj_type VARCHAR(50);
    cnt INTEGER;
BEGIN
    -- Get object type
    obj_type := NEW.object_type;

     -- 1. Every order has one or more line items
    IF obj_type = 'ORDER' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object
        WHERE source_object_id = NEW.ocel_id AND qualifier = 'CONTAINS';
        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Order %s must have at least one line item.', NEW.ocel_id));
        END IF;
    END IF;

    -- 2. Every line item has exactly one order
    IF obj_type = 'LINEITEM' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object
            WHERE target_object_id = NEW.ocel_id AND qualifier = 'CONTAINS';
        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log (message) VALUES (
                FORMAT('Lineitem %s belongs to no order.', NEW.ocel_id)
            );
        END IF;

        IF cnt > 1 THEN
            INSERT INTO experiments.violation_log (message) VALUES (
                FORMAT('Lineitem %s belongs to more than one order.', NEW.ocel_id)
            );
        END IF;
    END IF;

    -- 3. Every order has exactly one customer
    IF obj_type = 'ORDER' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object
        WHERE target_object_id = NEW.ocel_id AND qualifier = 'PLACES';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Order %s must have exactly one customer.', NEW.ocel_id));
        END IF;
    END IF;

    -- 6. Every delivery contains one or more line items
    IF obj_type = 'DELIVERY' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object
        WHERE source_object_id = NEW.ocel_id AND qualifier = 'DELIVERS';
        IF cnt = 0 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Delivery %s must contain at least one lineitem.', NEW.ocel_id));
        END IF;
    END IF;

    -- 7. Every line item refers to exactly one partsupp
    IF obj_type = 'LINEITEM' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object
        WHERE target_object_id = NEW.ocel_id AND qualifier = 'SUPPLIES';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Lineitem %s must refer to exactly one partsupp.', NEW.ocel_id));
        END IF;
    END IF;

    -- 9. Every delivery refers to exactly one customer
    IF obj_type = 'DELIVERY' THEN
        SELECT COUNT(*) INTO cnt FROM cm_ocel_1gb.object_object
        WHERE target_object_id = NEW.ocel_id AND qualifier = 'RECEIVES';
        IF cnt <> 1 THEN
            INSERT INTO experiments.violation_log (message)
            VALUES (FORMAT('Delivery %s can only refer to one customer.', NEW.ocel_id));
        END IF;
    END IF;


    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_object_cardinality ON cm_ocel_1gb.object;
CREATE CONSTRAINT TRIGGER trg_check_object_cardinality
AFTER INSERT ON cm_ocel_1gb.object
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION cm_ocel_1gb.check_object_cardinality();


