-- Target: LINEITEM (Many)
-- Source: ORDERS (One)
--- Return the entries for which the source appears more than 1 time. If empty set returned => ensures the 1 relation
SELECT
    clock_timestamp();

-- Ensures that the same order is not linked to multiple line items
SELECT
    oo1.target_object_id AS lineitem_id,
    COUNT(*) AS occurrence_count
FROM
    object_object oo1
WHERE
    oo1.source_object_type = 'ORDERS'
    AND oo1.target_object_type = 'LINEITEM'
GROUP BY
    oo1.target_object_id
HAVING
    COUNT(*) > 1;

-- ensures that no objects are left out + at least one coorelation exists
-- if omt.ocel_type = null, then no relation was found
-- Returns orders, that have no relaitons with Line Items.

-- The query returns the orders, for which no relations with line items was found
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
    AND omt.ocel_type_map = 'Line Item'
GROUP BY
    obj.ocel_id,
    obj.object_type
HAVING
    COUNT(omt.ocel_type) = 0;

-- Returns Line Items, that have no relaitons with Orders
SELECT
    obj.ocel_id,
    obj.object_type
FROM
    lineitem l
    LEFT JOIN object obj ON obj.ocel_id = l.li_lineitemkey
    AND l.object_type = obj.object_type
    LEFT JOIN object_object oo ON l.li_lineitemkey = oo.target_object_id
    AND oo.target_object_type = l.object_type
    LEFT JOIN object_map_type omt ON omt.ocel_type = oo.source_object_type
    AND omt.ocel_type_map = 'Order'
GROUP BY
    obj.ocel_id,
    obj.object_type
HAVING
    COUNT(omt.ocel_type) = 0;

SELECT
    clock_timestamp();