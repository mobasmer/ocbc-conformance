-- This query ensures that every event has the right number of objects associtaed. The number is always 1
SELECT
    clock_timestamp();

SELECT
    e.ocel_id AS event_id,
    emt.ocel_type_map,
    COUNT(eo.ocel_object_id) AS object_count
FROM
    event e
    JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
    LEFT JOIN event_object eo ON e.ocel_id = eo.ocel_event_id
    JOIN object_map_type omt ON omt.ocel_type_map = 'Order'
    LEFT JOIN object o ON o.ocel_id = eo.ocel_object_id
    AND eo.object_type = omt.ocel_type
    AND eo.object_type = o.object_type
WHERE
    emt.ocel_type_map = 'Create Order'
GROUP BY
    e.ocel_id,
    emt.ocel_type_map
HAVING
    COUNT(eo.ocel_object_id) != 1;


SELECT
    e.ocel_id AS event_id,
    emt.ocel_type_map,
    COUNT(eo.ocel_object_id) AS object_count
FROM
    event e
    JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
    LEFT JOIN event_object eo ON e.ocel_id = eo.ocel_event_id
    JOIN object_map_type omt ON omt.ocel_type_map = 'Line Item'
    LEFT JOIN object o ON o.ocel_id = eo.ocel_object_id
    AND eo.object_type = omt.ocel_type
    AND eo.object_type = o.object_type
WHERE
    (
        emt.ocel_type_map = 'Pick Item'
        OR emt.ocel_type_map = 'Wrap Item'
    )
GROUP BY
    e.ocel_id,
    emt.ocel_type_map
HAVING
    COUNT(eo.ocel_object_id) != 1;

SELECT
    e.ocel_id AS event_id,
    emt.ocel_type_map,
    COUNT(eo.ocel_object_id) AS object_count
FROM
    event e
    JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
    LEFT JOIN event_object eo ON e.ocel_id = eo.ocel_event_id
    JOIN object_map_type omt ON omt.ocel_type_map = 'Delivery'
    LEFT JOIN object o ON o.ocel_id = eo.ocel_object_id
    AND eo.object_type = omt.ocel_type
    AND eo.object_type = o.object_type
WHERE
    emt.ocel_type_map = 'Deliver Items'
GROUP BY
    e.ocel_id,
    emt.ocel_type_map
HAVING
    COUNT(eo.ocel_object_id) != 1;

SELECT
    clock_timestamp();