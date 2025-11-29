-- Nr6:
-- Every pick item sohuld be preceeded by precisely one (single arrow) create order event
-- Unary Precedence 
SELECT
    clock_timestamp();

WITH orders_and_lineitems AS (
    -- Get all orders and their related line items
    SELECT
        oo.source_object_id AS order_id,
        oo.source_object_type AS order_object_type,
        oo.target_object_id AS lineitem_id,
        oo.target_object_type AS lineitem_object_type
    FROM
        object_object oo
        JOIN object_map_type omt_o ON omt_o.ocel_type = oo.source_object_type
        AND omt_o.ocel_type_map = 'Order'
        JOIN object_map_type omt_li ON omt_li.ocel_type = oo.target_object_type
        AND omt_li.ocel_type_map = 'Line Item'
)
SELECT
    'Unary Precedence:  pick item - create order',
    pi.ocel_id,
    pi.ocel_time
FROM
    event_pickItem pi
    JOIN event_object eo_li ON pi.ocel_id = eo_li.ocel_event_id
    JOIN orders_and_lineitems o_li ON eo_li.ocel_object_id = o_li.lineitem_id -- join create order events.
    LEFT JOIN (
        SELECT
            eo_o.ocel_object_id,
            eo_o.object_type,
            co.ocel_id AS co_event_id,
            co.ocel_time
        FROM
            event_object eo_o
            JOIN event_createorder co ON co.ocel_id = eo_o.ocel_event_id
    ) co_events -- object type does not have to be checked, because they are already correct
    ON co_events.ocel_object_id = o_li.order_id --  
    AND pi.ocel_time > co_events.ocel_time
GROUP BY
    pi.ocel_id,
    pi.ocel_time
HAVING
    -- get all pick items, which do not have EXACTLY 1 associtated create order
    COUNT(co_events.co_event_id) != 1;

-- MIN does not play any role - jsut for the syntax. all pick items, which happen before the associated create order
SELECT
    clock_timestamp();

-- danach precedence UND response davor
-- nochmal schauen: sind nur die relevant, die davor befunden sind