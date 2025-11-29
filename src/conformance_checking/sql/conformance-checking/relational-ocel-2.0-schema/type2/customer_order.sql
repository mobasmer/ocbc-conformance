-- Target: CUSTOMER (One)
-- Source: ORDERS (Many)
-- Every order has a customer, but not every customer has an order.
--- Return the entris for which the source appear more than 1 time. If empty set returned => ensures the 1 relation
SELECT
    clock_timestamp();

SELECT
    oo1.source_object_id AS ORDERS_id,
    COUNT(*) AS occurrence_count
FROM
    object_object oo1
WHERE
    oo1.source_object_type = 'ORDERS'
    AND oo1.target_object_type = 'CUSTOMER'
GROUP BY
    oo1.source_object_id
HAVING
    COUNT(*) > 1;

-- ensures that no objects are left out
SELECT
    obj.ocel_id,
    obj.object_type
FROM
    orders o
    LEFT JOIN object obj ON obj.ocel_id = o.o_orderkey
    AND o.object_type = obj.object_type
    LEFT JOIN object_object oo ON o.o_orderkey = oo.source_object_id
    AND oo.source_object_type = o.object_type
    LEFT JOIN object_map_type omt ON omt.ocel_type = oo.target_object_type
    AND omt.ocel_type_map = 'Customer'
GROUP BY
    obj.ocel_id,
    obj.object_type
HAVING
    COUNT(omt.ocel_type) = 0;

SELECT
    clock_timestamp();