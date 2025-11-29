-- Type VII (AOC cardinalities (O)): Each object o ∈ O must only refer to
-- as many events as always and/or eventually required for its corresponding activity.

-- can only change upon insertion of new events - so check whenever inserting new event-object relations
-- and do both AOC directions at once

--SET search_path TO cm_fk_1gb;

CREATE OR REPLACE FUNCTION bulk_check_aoc_cardinalities_objects() RETURNS void AS $$
BEGIN
        INSERT INTO experiments.violation_log(message)
            (
             SELECT FORMAT('AOC constraint violated for object ID %s of type %s with event of type %s: count = %s',
                           d.d_deliverykey, 'Delivery', 'Deliver Items', COUNT(DISTINCT edi.event_id))
             FROM cm_fk_1gb.delivery d
                      LEFT JOIN cm_fk_1gb.event_deliveritems edi ON d.d_deliverykey = edi.edi_deliverykey
             GROUP by d.d_deliverykey
             HAVING COUNT(DISTINCT edi.event_id) <> 1
             UNION ALL
             SELECT FORMAT('AOC constraint violated for object ID %s of type %s with event of type %s: count = %s',
                           o.o_orderkey, 'Orders', 'Create Order', COUNT(DISTINCT eco.event_id))
             FROM cm_fk_1gb.orders o
                      LEFT JOIN cm_fk_1gb.event_createorder eco ON o.o_orderkey = eco.eco_orderkey
             GROUP by o.o_orderkey
             HAVING COUNT(DISTINCT eco.event_id) <> 1
             UNION ALL
             SELECT FORMAT('AOC constraint violated for object ID %s of type %s with event of type %s: count = %s',
                           CONCAT(li.l_linenumber::text, l_orderkey::text), 'Line Item', 'Wrap Item', COUNT(DISTINCT ewi.event_id))
             FROM cm_fk_1gb.lineitem li
                      LEFT JOIN cm_fk_1gb.event_wrapitem ewi ON li.l_linenumber = ewi.ewi_linenumber AND li.l_orderkey = ewi.ewi_orderkey
             GROUP by li.l_linenumber, li.l_orderkey
             HAVING COUNT(DISTINCT ewi.event_id) > 1
             UNION ALL
             SELECT FORMAT('AOC constraint violated for object ID %s of type %s with event of type %s: count = %s',
                           CONCAT(li.l_linenumber::text, l_orderkey::text), 'Line Item', 'Pick Item', COUNT(DISTINCT e.event_id))
             FROM cm_fk_1gb.lineitem li
                      LEFT JOIN cm_fk_1gb.event_pickitem e ON li.l_linenumber = e.epi_linenumber AND li.l_orderkey = e.epi_orderkey
             GROUP by li.l_linenumber, li.l_orderkey
             HAVING COUNT(DISTINCT e.event_id) > 1
            );
END;
$$ LANGUAGE plpgsql;



