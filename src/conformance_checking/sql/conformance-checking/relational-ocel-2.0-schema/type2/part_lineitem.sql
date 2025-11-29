-- Target: PART (One)
-- Source: LINEITEM (Many)
-- Every Order Line has a product, but not every product has an order line.
--- Return the entris for which the source appear more than 1 time. If empty set returned => ensures the 1 relation
SELECT
    clock_timestamp();

SELECT
    oo1.source_object_id AS LINEITEM_id,
    COUNT(*) AS occurrence_count
FROM
    object_object oo1
WHERE
    oo1.source_object_type = 'LINEITEM'
    AND oo1.target_object_type = 'PART'
GROUP BY
    oo1.source_object_id
HAVING
    COUNT(*) > 1;

--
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
    AND omt.ocel_type_map = 'Product'
GROUP BY
    obj.ocel_id,
    obj.object_type
HAVING
    COUNT(omt.ocel_type) = 0;

SELECT
    clock_timestamp();