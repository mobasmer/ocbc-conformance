-- Target: DELIVERY (One)
-- Source: LINEITEM (Many)
-- Every order line has one delivery, and every delivery is assigned to at least one order line.
--- Return the entris for which the source appear more than 1 time. If empty set returned => ensures the 1 relation
SELECT
    clock_timestamp();

SELECT
    oo1.source_object_id AS lineitem_id,
    COUNT(*) AS occurrence_count
FROM
    object_object oo1
WHERE
    oo1.source_object_type = 'LINEITEM'
    AND oo1.target_object_type = 'DELIVERY'
GROUP BY
    oo1.source_object_id
HAVING
    COUNT(*) > 1;

-- ensures that no objects are left out
SELECT
    obj.ocel_id,
    obj.object_type
FROM
    lineitem l
    LEFT JOIN object obj ON obj.ocel_id = l.li_lineitemkey
    AND l.object_type = obj.object_type
    LEFT JOIN object_object oo ON l.li_lineitemkey = oo.source_object_id
    AND oo.source_object_type = l.object_type
    LEFT JOIN object_map_type omt ON omt.ocel_type = oo.target_object_type
    AND omt.ocel_type_map = 'Delivery'
GROUP BY
    obj.ocel_id,
    obj.object_type
HAVING
    COUNT(omt.ocel_type) = 0;

SELECT
    obj.ocel_id,
    obj.object_type
FROM
    delivery d
    LEFT JOIN object obj ON obj.ocel_id = d.d_deliverykey
    AND d.object_type = obj.object_type
    LEFT JOIN object_object oo ON d.d_deliverykey = oo.target_object_id
    AND oo.target_object_type = d.object_type
    LEFT JOIN object_map_type omt ON omt.ocel_type = oo.source_object_type
    AND omt.ocel_type_map = 'Line Item'
GROUP BY
    obj.ocel_id,
    obj.object_type
HAVING
    COUNT(omt.ocel_type) = 0;

SELECT
    clock_timestamp();