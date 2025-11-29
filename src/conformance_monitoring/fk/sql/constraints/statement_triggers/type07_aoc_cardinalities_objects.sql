-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

--SET search_path TO cm_fk_1gb;
-- grant usage on schema cm_fk_1gb to public;

-- Trigger function to enforce cardinalities on delivery
CREATE OR REPLACE FUNCTION report_aoc_cardinality_violation_delivery() RETURNS TRIGGER AS
$$
DECLARE
BEGIN
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('Object %s of type %s is not linked to exactly one event of type %s', d.d_deliverykey, 'Delivery',
                  'Deliver Items')
    FROM new_deliveries d
             JOIN ocbc.cm_fk_1gb.event_deliveritems e ON edi_deliverykey = d.d_deliverykey
    GROUP BY d.d_deliverykey
    HAVING COUNT(e.event_id) <> 1;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on delivery for deliver item
DROP TRIGGER IF EXISTS trg_check_edi_delivery_cardinalities ON cm_fk_1gb.delivery;
CREATE TRIGGER trg_check_edi_delivery_cardinalities
    AFTER INSERT
    ON ocbc.cm_fk_1gb.delivery
    REFERENCING NEW TABLE AS new_deliveries
    FOR EACH STATEMENT
EXECUTE FUNCTION report_aoc_cardinality_violation_delivery();


-- Trigger function to enforce cardinalities on orders
CREATE OR REPLACE FUNCTION report_aoc_cardinality_violation_order() RETURNS TRIGGER AS
$$
DECLARE
BEGIN
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('Object %s of type %s is not linked to exactly one event of type %s', o.o_orderkey, 'Order',
                  'Create Order')
    FROM new_orders o
             JOIN ocbc.cm_fk_1gb.event_createorder e ON o.o_orderkey = e.eco_orderkey
    GROUP BY o.o_orderkey
    HAVING COUNT(e.event_id) <> 1;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on order for create order
DROP TRIGGER IF EXISTS trg_check_eco_order_cardinalities ON cm_fk_1gb.orders;
CREATE TRIGGER trg_check_eco_order_cardinalities
    AFTER INSERT
    ON ocbc.cm_fk_1gb.orders
    REFERENCING NEW TABLE AS new_orders
    FOR EACH STATEMENT
EXECUTE FUNCTION report_aoc_cardinality_violation_order();

-- TODO: check for newly inserted events whether the referenced objects are affected in their cardinalities
-- Trigger function to enforce cardinalities on orders
CREATE OR REPLACE FUNCTION report_aoc_cardinality_violation_delivery_event() RETURNS TRIGGER AS
$$
DECLARE
BEGIN
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('Object %s of type %s is not linked to exactly one event of type %s', d.d_deliverykey, 'Delivery',
                  'Deliver Items')
    FROM ocbc.cm_fk_1gb.delivery d
            LEFT JOIN cm_fk_1gb.event_deliveritems e ON e.edi_deliverykey = d.d_deliverykey
    WHERE d.d_deliverykey IN (SELECT ne.edi_deliverykey FROM new_edi ne)
    GROUP BY d.d_deliverykey
    HAVING COUNT(e.event_id) <> 1;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on delivery for deliver item
DROP TRIGGER IF EXISTS trg_check_edi_delivery_cardinalities_2 ON ocbc.cm_fk_1gb.event_deliveritems;
CREATE TRIGGER trg_check_edi_delivery_cardinalities_2
    AFTER INSERT
    ON ocbc.cm_fk_1gb.event_deliveritems
    REFERENCING NEW TABLE AS new_edi
    FOR EACH STATEMENT
EXECUTE FUNCTION report_aoc_cardinality_violation_delivery_event();

-- Trigger function to enforce cardinalities on orders
CREATE OR REPLACE FUNCTION report_aoc_cardinality_violation_order_event() RETURNS TRIGGER AS
$$
DECLARE
BEGIN
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('Object %s of type %s is not linked to exactly one event of type %s', o.o_orderkey, 'Order',
                  'Create Order')
    FROM ocbc.cm_fk_1gb.orders o
             LEFT JOIN cm_fk_1gb.event_createorder e ON o.o_orderkey = e.eco_orderkey
    WHERE o_orderkey IN (SELECT ne.eco_orderkey FROM new_eco ne)
    GROUP BY o.o_orderkey
    HAVING COUNT(e.event_id) <> 1;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on order for create order
DROP TRIGGER IF EXISTS trg_check_eco_order_cardinalities_2 ON ocbc.cm_fk_1gb.event_createorder;
CREATE TRIGGER trg_check_eco_order_cardinalities_2
    AFTER INSERT
    ON ocbc.cm_fk_1gb.event_createorder
    REFERENCING NEW TABLE AS new_eco
    FOR EACH STATEMENT
EXECUTE FUNCTION report_aoc_cardinality_violation_order_event();

-- Trigger function to enforce cardinalities on orders
CREATE OR REPLACE FUNCTION check_ewi_lineitem_cardinalities() RETURNS TRIGGER AS
$$
DECLARE
BEGIN
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('Object %s of type %s is not linked to exactly one event of type %s',
                  CONCAT(li.l_linenumber::text, li.l_orderkey::text), 'Line Item', 'Wrap Item')
    FROM ocbc.cm_fk_1gb.lineitem li
             LEFT JOIN cm_fk_1gb.event_wrapitem e ON li.l_linenumber = e.ewi_linenumber AND li.l_orderkey = e.ewi_orderkey
    WHERE (li.l_linenumber, li.l_orderkey)IN (SELECT ne.ewi_linenumber, ne.ewi_orderkey FROM new_ewi ne)
    GROUP BY li.l_linenumber, li.l_orderkey
    HAVING COUNT(e.event_id) > 1;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on order for create order
DROP TRIGGER IF EXISTS trg_check_ewi_lineitem_cardinalities ON ocbc.cm_fk_1gb.event_wrapitem;
CREATE TRIGGER trg_check_ewi_lineitem_cardinalities
    AFTER INSERT
    ON ocbc.cm_fk_1gb.event_wrapitem
    REFERENCING NEW TABLE AS new_ewi
    FOR EACH STATEMENT
EXECUTE FUNCTION check_ewi_lineitem_cardinalities();

-- Trigger function to enforce cardinalities on orders
CREATE OR REPLACE FUNCTION check_epi_lineitem_cardinalities() RETURNS TRIGGER AS
$$
DECLARE
BEGIN
    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT('Object %s of type %s is not linked to exactly one event of type %s',
                  CONCAT(li.l_linenumber::text, li.l_orderkey::text), 'Line Item', 'Pick Item')
    FROM ocbc.cm_fk_1gb.lineitem li
             LEFT JOIN cm_fk_1gb.event_pickitem e ON li.l_linenumber = e.epi_linenumber AND li.l_orderkey = e.epi_orderkey
    WHERE (li.l_linenumber, li.l_orderkey)IN (SELECT ne.epi_linenumber, ne.epi_orderkey FROM new_epi ne)
    GROUP BY li.l_linenumber, li.l_orderkey
    HAVING COUNT(e.event_id) > 1;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Create the trigger on order for create order
DROP TRIGGER IF EXISTS trg_check_epi_lineitem_cardinalities ON ocbc.cm_fk_1gb.event_pickitem;
CREATE TRIGGER trg_check_epi_lineitem_cardinalities
    AFTER INSERT
    ON ocbc.cm_fk_1gb.event_pickitem
    REFERENCING NEW TABLE AS new_epi
    FOR EACH STATEMENT
EXECUTE FUNCTION check_epi_lineitem_cardinalities();


