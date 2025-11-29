SELECT
    clock_timestamp();

SELECT
    o.o_orderkey,
    COUNT(co.ocel_object_id) AS event_count
FROM
    orders o
    LEFT JOIN event_createorder co ON co.ocel_object_id = o.o_orderkey
GROUP BY
    o.o_orderkey
HAVING
    COUNT(co.ocel_object_id) != 1;

SELECT
    li.li_lineitemkey,
    COUNT(pi.ocel_object_id) AS event_count
FROM
    lineitem li
    LEFT JOIN event_pickitem pi ON pi.ocel_object_id = li.li_lineitemkey
GROUP BY
    li.li_lineitemkey
HAVING
    COUNT(pi.ocel_object_id) != 1;

SELECT
    li.li_lineitemkey,
    COUNT(wi.ocel_object_id) AS event_count
FROM
    lineitem li
    LEFT JOIN event_wrapitem wi ON wi.ocel_object_id = li.li_lineitemkey
GROUP BY
    li.li_lineitemkey
HAVING
    COUNT(wi.ocel_object_id) != 1;

SELECT
    d.d_deliverykey,
    COUNT(di.ocel_object_id) AS event_count
FROM
    delivery d
    LEFT JOIN event_deliveritems di ON di.ocel_object_id = d.d_deliverykey
GROUP BY
    d.d_deliverykey
HAVING
    COUNT(di.ocel_object_id) != 1;

SELECT
    clock_timestamp();