-- Nr. 8
-- wrap items must be followed exactly one deliver items
-- Return wrap item events, for which conwitions are not met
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
        JOIN object_map_type omt_o ON omt_o.ocel_type = oo.source_object_type
        AND omt_o.ocel_type_map = 'Line Item'
        JOIN object_map_type omt_li ON omt_li.ocel_type = oo.target_object_type
        AND omt_li.ocel_type_map = 'Delivery'
)
SELECT
    'Unary Response: wrap item - delivery items',
    wi.ocel_id,
    wi.ocel_time
FROM
    event_wrapItem wi
    JOIN event_object eo_o ON wi.ocel_id = eo_o.ocel_event_id
    JOIN lineItems_and_deliveries li_d ON eo_o.ocel_object_id = li_d.lineitem_id -- join deliver items events based on id.
    LEFT JOIN (
        SELECT
            eo_li.ocel_object_id,
            eo_li.object_type,
            di.ocel_id AS di_event_id,
            di.ocel_time
        FROM
            event_object eo_li
            JOIN event_deliverItems di ON di.ocel_id = eo_li.ocel_event_id
    ) di_events -- object type does not have to be checked, becasue this is already done in the WITH clause
    ON di_events.ocel_object_id = li_d.deliveryitems_id
    AND wi.ocel_time < di_events.ocel_time
GROUP BY
    wi.ocel_id,
    wi.ocel_time -- if count = 0 -> all the mathcing result will be returned
HAVING
    -- Select wrap items what and not followed by exactly one deliver items
    COUNT(di_events.di_event_id) != 1;

SELECT
    clock_timestamp();