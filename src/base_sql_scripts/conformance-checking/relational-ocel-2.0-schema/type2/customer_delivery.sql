-- Target: CUSTOMER (Many)
-- Source: DELIVERY (One)
-- Every delivery has an assigned customer, but not every customer has a reference to a delivery.
--- Return the entris for which the source appear more than 1 time. If empty set returned => ensures the 1 relation
-- TODO: source and target - check it is not direct realtion between source - target and one-many--- check
SELECT
    clock_timestamp();

SELECT
    oo1.source_object_id AS DELIVERY_id,
    COUNT(*) AS occurrence_count
FROM
    object_object oo1
WHERE
    oo1.source_object_type = 'DELIVERY'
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
    delivery d
    LEFT JOIN object obj ON obj.ocel_id = d.d_deliverykey
    AND d.object_type = obj.object_type
    LEFT JOIN object_object oo ON d.d_deliverykey = oo.source_object_id
    AND oo.source_object_type = d.object_type
    LEFT JOIN object_map_type omt ON omt.ocel_type = oo.target_object_type
    AND omt.ocel_type_map = 'Customer'
GROUP BY
    obj.ocel_id,
    obj.object_type
HAVING
    COUNT(omt.ocel_type) = 0;

SELECT
    clock_timestamp();