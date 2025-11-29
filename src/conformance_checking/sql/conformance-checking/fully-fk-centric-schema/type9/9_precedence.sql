-- Nr. 9
-- every deliver items must be precedded by at least one (single arrow) wrap items
-- Returns deliveries for which the conditions are not met. Starting point are deliveries
SELECT
    clock_timestamp();

SELECT
    'Precedence: deliver items - wrap item',
    di.ocel_id,
    di.ocel_time
FROM
    lineitem li
    JOIN event_deliveritems di ON di.ocel_object_id = li.d_deliverykey
    LEFT JOIN event_wrapitem wi ON wi.ocel_object_id = li.li_lineitemkey
    AND di.ocel_time > wi.ocel_time
GROUP BY
    di.ocel_id,
    di.ocel_time
HAVING
    COUNT(wi.ocel_id) < 1;

SELECT
    clock_timestamp();