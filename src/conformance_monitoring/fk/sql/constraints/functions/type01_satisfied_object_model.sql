CREATE OR REPLACE FUNCTION cm_fk_1gb.bulk_check_object_object_cardinality() RETURNS void AS
$$
BEGIN
    INSERT INTO experiments.violation_log(message)
        (SELECT FORMAT(
                        'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %',
                        d.d_deliverykey, 'Delivery', 'Line Item', COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)))
         FROM cm_fk_1gb.delivery d
                  LEFT JOIN cm_fk_1gb.lineitem li ON li.d_deliverykey = d.d_deliverykey
         GROUP BY d.d_deliverykey
         HAVING COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)) = 0)
    UNION ALL
    (SELECT FORMAT(
                    'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %',
                    o.o_orderkey, 'Orders', 'Line Item', COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)))
     FROM cm_fk_1gb.orders o
              LEFT JOIN cm_fk_1gb.lineitem li ON li.l_orderkey = o.o_orderkey
     GROUP BY o.o_orderkey
     HAVING COUNT(DISTINCT (li.l_orderkey, li.l_linenumber)) = 0)
    );

END;
$$ LANGUAGE plpgsql;




