-- Checks the 1-to-1 relationship between objects and events. For every object should be one event.
SELECT
    clock_timestamp();

SELECT
    o.ocel_id AS object_id,
    omt.ocel_type_map,
    COUNT(eo.object_type) AS event_count
FROM
    object o
    JOIN object_map_type omt ON omt.ocel_type = o.object_type
    AND omt.ocel_type_map = 'Order'
    LEFT JOIN event_object eo ON o.ocel_id = eo.ocel_object_id
    AND eo.object_type = o.object_type
    LEFT JOIN event e ON e.ocel_id = eo.ocel_event_id
    JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
    AND emt.ocel_type_map = 'Create Order'
GROUP BY
    o.ocel_id,
    omt.ocel_type_map
HAVING
    COUNT(eo.object_type) != 1;

SELECT
    o.ocel_id AS object_id,
    omt.ocel_type_map,
    COUNT(emt.ocel_type) AS event_count
FROM
    object o
    JOIN object_map_type omt ON omt.ocel_type = o.object_type
    AND omt.ocel_type_map = 'Line Item'
    LEFT JOIN event_object eo ON o.ocel_id = eo.ocel_object_id
    AND eo.object_type = o.object_type
    LEFT JOIN event e ON e.ocel_id = eo.ocel_event_id
    JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
    AND emt.ocel_type_map = 'Pick Item'
GROUP BY
    o.ocel_id,
    omt.ocel_type_map
HAVING
    COUNT(emt.ocel_type) != 1;

SELECT
    o.ocel_id AS object_id,
    omt.ocel_type_map,
    COUNT(emt.ocel_type) AS event_count
FROM
    object o
    JOIN object_map_type omt ON omt.ocel_type = o.object_type
    AND omt.ocel_type_map = 'Line Item'
    LEFT JOIN event_object eo ON o.ocel_id = eo.ocel_object_id
    AND eo.object_type = o.object_type
    LEFT JOIN event e ON e.ocel_id = eo.ocel_event_id
    JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
    AND emt.ocel_type_map = 'Wrap Item'
GROUP BY
    o.ocel_id,
    omt.ocel_type_map
HAVING
    COUNT(emt.ocel_type) != 1;

SELECT
    o.ocel_id AS object_id,
    omt.ocel_type_map,
    COUNT(eo.object_type) AS event_count
FROM
    object o
    JOIN object_map_type omt ON omt.ocel_type = o.object_type
    AND omt.ocel_type_map = 'Delivery'
    LEFT JOIN event_object eo ON o.ocel_id = eo.ocel_object_id
    AND eo.object_type = o.object_type
    LEFT JOIN event e ON e.ocel_id = eo.ocel_event_id
    JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
    AND emt.ocel_type_map = 'Deliver Items'
GROUP BY
    o.ocel_id,
    omt.ocel_type_map
HAVING
    COUNT(eo.object_type) != 1;

SELECT
    clock_timestamp();