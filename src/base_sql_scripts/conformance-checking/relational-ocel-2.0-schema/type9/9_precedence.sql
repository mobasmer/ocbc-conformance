-- Nr. 9
-- every deliver items must be precedded by at least one (single arrow) wrap items
-- Returns deliveries for which the conditions are not met. Starting point are deliveries
SELECT
    clock_timestamp();

WITH lineItems_and_deliveries AS (
    -- Get all orders and their related line items
    SELECT
        oo.source_object_id AS lineitem_id,
        oo.source_object_type AS lineitem_object_type,
        oo.target_object_id AS deliveryitems_id,
        oo.target_object_type AS deliver_item_object_type
    FROM
        object_object oo
        JOIN object_map_type omt_li ON omt_li.ocel_type = oo.source_object_type
        AND omt_li.ocel_type_map = 'Line Item'
        JOIN object_map_type omt_d ON omt_d.ocel_type = oo.target_object_type
        AND omt_d.ocel_type_map = 'Delivery'
)
SELECT
    'Precedence: deliver items - wrap item',
    di.ocel_id,
    di.ocel_time
FROM
    event_deliverItems di
    JOIN event_object eo_o ON di.ocel_id = eo_o.ocel_event_id
    JOIN lineItems_and_deliveries li_d ON eo_o.ocel_object_id = li_d.deliveryitems_id -- join deliver items events based on id.
    LEFT JOIN (
        SELECT
            eo_li.ocel_object_id,
            eo_li.object_type,
            wi.ocel_id AS wi_event_id,
            wi.ocel_time
        FROM
            event_object eo_li
            JOIN event_wrapItem wi ON wi.ocel_id = eo_li.ocel_event_id
    ) wi_events -- object type does not have to be checked, becasue this is already done in the WITH clause
    ON wi_events.ocel_object_id = li_d.lineitem_id
    AND di.ocel_time > wi_events.ocel_time
GROUP BY
    di.ocel_id,
    di.ocel_time -- if count = 0 -> all the mathcing result will be returned
HAVING
    -- Select deliveries that are not followed by at least one wrap item
    COUNT(wi_events.wi_event_id) < 1;

-- OR select deliveries that happened before the earliest wrap item for associtated line items
SELECT
    clock_timestamp();