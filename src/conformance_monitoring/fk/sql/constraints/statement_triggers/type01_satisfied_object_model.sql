-- Trigger function to enforce cardinality constraints on object-object relations
-- SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE FUNCTION cm_fk_1gb.bulk_check_order_cardinality() RETURNS trigger AS
$$
BEGIN
    INSERT INTO experiments.violation_log(message)
        (SELECT FORMAT(
                        'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %',
                        o.o_orderkey, 'Orders', 'Line Item', COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)))
         FROM new_orders o
                  LEFT JOIN cm_fk_1gb.lineitem li ON li.l_orderkey = o.o_orderkey
         GROUP BY o.o_orderkey
         HAVING COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)) = 0
            -- WHERE no.object_type IN ('LINEITEM', 'ORDER', 'DELIVERY')
        );
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_bulk_check_order_cardinality ON cm_fk_1gb.orders;
CREATE TRIGGER trg_bulk_check_order_cardinality
    AFTER INSERT
    ON cm_fk_1gb.orders
    REFERENCING NEW TABLE AS new_orders
    FOR EACH STATEMENT
EXECUTE FUNCTION cm_fk_1gb.bulk_check_order_cardinality();

CREATE OR REPLACE FUNCTION cm_fk_1gb.bulk_check_delivery_cardinality() RETURNS trigger AS
$$
BEGIN
    INSERT INTO experiments.violation_log(message)
        (SELECT FORMAT(
                        'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %',
                        d.d_deliverykey, 'Delivery', 'Line Item', COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)))
         FROM new_deliveries d
                  LEFT JOIN cm_fk_1gb.lineitem li ON li.d_deliverykey = d.d_deliverykey
         GROUP BY d.d_deliverykey
         HAVING COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)) = 0);
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_bulk_check_delivery_cardinality ON cm_fk_1gb.delivery;
CREATE TRIGGER trg_bulk_check_delivery_cardinality
    AFTER INSERT
    ON cm_fk_1gb.delivery
    REFERENCING NEW TABLE AS new_deliveries
    FOR EACH STATEMENT
EXECUTE FUNCTION cm_fk_1gb.bulk_check_delivery_cardinality();



