-- Nr. 9
-- every deliver items must be precedded by at least one (single arrow) wrap items
-- Returns deliveries for which the conditions are not met. Starting point are deliveries
SELECT
    clock_timestamp();

WITH deliver_items AS (
    SELECT
        pi.ocel_id AS ocel_id,
        pi.ocel_time,
        d.d_deliverykey
    FROM
        event_object eo_li
        JOIN event_DeliverItems pi ON eo_li.ocel_event_id = pi.ocel_id
        JOIN object d_o ON eo_li.ocel_object_id = d_o.ocel_id
        JOIN object_map_type omt_li ON d_o.object_type = omt_li.ocel_type
        AND omt_li.ocel_type_map = 'Delivery'
        JOIN delivery d ON d.d_deliverykey = d_o.ocel_id
),
wrap_items AS (
    SELECT
        pi.ocel_id AS wi_event_id,
        pi.ocel_time,
        li.d_deliverykey
    FROM
        event_object eo_li
        JOIN event_wrapItem pi ON eo_li.ocel_event_id = pi.ocel_id
        JOIN object li_o ON eo_li.ocel_object_id = li_o.ocel_id
        JOIN object_map_type omt_li ON li_o.object_type = omt_li.ocel_type
        AND omt_li.ocel_type_map = 'Line Item'
        JOIN lineitem li ON li.li_lineitemkey = li_o.ocel_id
)
SELECT
    'Precedence: deliver items - wrap item',
    di.ocel_id,
    di.ocel_time
FROM
    deliver_items di
    LEFT JOIN wrap_items wi ON wi.d_deliverykey = di.d_deliverykey
    AND di.ocel_time > wi.ocel_time
GROUP BY
    di.ocel_id,
    di.ocel_time
HAVING
    COUNT(wi.wi_event_id) < 1;

SELECT
    clock_timestamp();