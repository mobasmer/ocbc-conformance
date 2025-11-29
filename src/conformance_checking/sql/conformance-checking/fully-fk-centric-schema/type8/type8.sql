SELECT
    clock_timestamp();

SELECT
    co.ocel_id AS event_id,
    COUNT(co.ocel_object_id) AS object_count
FROM
    event_createorder co
    LEFT JOIN orders o ON o.o_orderkey = co.ocel_object_id
GROUP BY
    co.ocel_id
HAVING
    COUNT(co.ocel_object_id) != 1;

SELECT
    pi.ocel_id AS event_id,
    COUNT(pi.ocel_object_id) AS object_count
FROM
    event_pickitem pi
    LEFT JOIN lineitem li ON li.li_lineitemkey = pi.ocel_object_id
GROUP BY
    pi.ocel_id
HAVING
    COUNT(pi.ocel_object_id) != 1;

SELECT
    wi.ocel_id AS event_id,
    COUNT(wi.ocel_object_id) AS object_count
FROM
    event_wrapitem wi
    LEFT JOIN lineitem li ON li.li_lineitemkey = wi.ocel_object_id
GROUP BY
    wi.ocel_id
HAVING
    COUNT(wi.ocel_object_id) != 1;

SELECT
    di.ocel_id AS event_id,
    COUNT(di.ocel_object_id) AS object_count
FROM
    event_deliveritems di
    LEFT JOIN delivery d ON d.d_deliverykey = di.ocel_object_id
GROUP BY
    di.ocel_id
HAVING
    COUNT(di.ocel_object_id) != 1;

SELECT
    clock_timestamp();