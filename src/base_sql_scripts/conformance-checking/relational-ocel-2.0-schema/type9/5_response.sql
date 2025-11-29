-- black dot indicates the reference (source) events
-- Single arrow = precisely one
-- Double arrow = at least one 
-- Nr 5
--  -> every create order must be followed by at least one (double arrow) pick item
-- TODO: give the violation type
-- query will return CO events, that are not followed by EVERY PI events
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
    'Response: create order - pick item',
    co.ocel_id,
    co.ocel_time
FROM
    event_createorder co
    JOIN event_object eo_o ON co.ocel_id = eo_o.ocel_event_id
    JOIN orders_and_lineitems o_li ON eo_o.ocel_object_id = o_li.order_id -- join pick item events based on id.
    LEFT JOIN (
        SELECT
            eo_li.ocel_object_id,
            eo_li.object_type,
            pi.ocel_id AS pi_event_id,
            pi.ocel_time
        FROM
            event_object eo_li
            JOIN event_pickItem pi ON pi.ocel_id = eo_li.ocel_event_id
    ) pi_events -- object type does not have to be checked, becasue this is already done in the WITH clause for o_li and for pi_events
    ON pi_events.ocel_object_id = o_li.lineitem_id -- Only entries that matter. If no pick items happen after, then NULL will be returned
    AND co.ocel_time < pi_events.ocel_time
GROUP BY
    co.ocel_id,
    co.ocel_time
HAVING
    COUNT(pi_events.pi_event_id) < 1;

-- Look at before and after form paper 2. Wenn es  ≥ 0 - heisst, dass es nicht restriktiv ist
-- so wie frueher: war non-precedence
SELECT
    clock_timestamp();