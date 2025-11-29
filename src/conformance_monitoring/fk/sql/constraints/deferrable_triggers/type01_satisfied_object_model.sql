-- Todo: Reconsider whether it is better to somehow execute check after each event or after each object-object relation insertion
    -- but when only doing it after object-object relation insertion, it is not possible to check 1..N or 1..1 cardinality constraints
    -- as we do not check for non-existence.

  -- Check cardinality constraints based on object type

    -- 1. Every order has one or more line items
    -- TODO: Needs to be checked here as it is 1..n cardinality

    -- 2. Every line item has exactly one order
    -- Realized through modeling FOREIGN KEY + NOT NULL

    -- 3. Every order has exactly one customer
    -- Realized through modeling FOREIGN KEY + NOT NULL

    -- 4. Every customer has zero or more deliveries
    -- No need to check as 0..n cardinality

    -- 5. Every line item is connected to zero or one delivery
    -- Realized through modeling FOREIGN KEY (allowing NULLs)
    -- TODO: Temporal cardinality needs to be accounted for here - 0..1 always, and 1 eventually.
    -- Could argue that we use query from conformance checking here as it represents the check for eventual fulfillment.
    -- and thus sufficient to model with FK allowing NULLs?

    -- 6. Every delivery (always) contains one or more line items
    --> checking after insertion of delivery once, and then only upon updates as insertions cannot violate 1..n cardinality ?
    -- but if we do not even consider updates, we can just check after insertion of delivery once.
    -- TODO: Needs to be checked here as it is 1..n cardinality

    -- 7. Every line item refers to exactly one partsupp
    -- Realized through modeling FOREIGN KEY + NOT NULL

    -- 8. Every customer places zero or more orders
    -- No need to check as 0..n cardinality

    -- 9. Every delivery refers to exactly one customer
    -- Realized through modeling as FOREIGN KEY + NOT NULL

SET search_path TO cm_fk_1gb;


CREATE OR REPLACE FUNCTION check_delivery_cardinality() RETURNS trigger AS $$
DECLARE
    cnt INT;
BEGIN
    SELECT COUNT(*) INTO cnt
    FROM lineitem li
    WHERE li.d_deliverykey = NEW.d_deliverykey;
    IF cnt < 1 THEN
        INSERT INTO experiments.violation_log(message)
        VALUES(FORMAT('Delivery %s must have one or more line items.', NEW.d_deliverykey));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_delivery_li_cardinality ON cm_fk_1gb.delivery;
CREATE CONSTRAINT TRIGGER trg_check_delivery_li_cardinality
AFTER INSERT ON cm_fk_1gb.delivery
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION check_delivery_cardinality();

CREATE OR REPLACE FUNCTION check_order_cardinality() RETURNS trigger AS $$
DECLARE
    cnt INT;
BEGIN
    SELECT COUNT(*) INTO cnt
    FROM lineitem li
    WHERE li.l_orderkey = NEW.o_orderkey;
    IF cnt < 1 THEN
        INSERT INTO experiments.violation_log(message)
        VALUES(FORMAT('Delivery %s must have one or more line items.', NEW.d_deliverykey));
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_order_li_cardinality ON cm_fk_1gb.orders;
CREATE CONSTRAINT TRIGGER trg_check_order_li_cardinality
AFTER INSERT ON cm_fk_1gb.orders
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION check_order_cardinality();
