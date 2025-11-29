-- Nr6:
-- Every pick item sohuld be preceeded by precisely one (single arrow) create order event
-- Unary Precedence 
SELECT
  clock_timestamp();

WITH pick_items AS (
  SELECT
    pi.ocel_id AS ocel_id,
    pi.ocel_time,
    li.l_orderkey
  FROM
    event_object eo_li
    JOIN event_pickItem pi ON eo_li.ocel_event_id = pi.ocel_id
    JOIN object li_o ON eo_li.ocel_object_id = li_o.ocel_id
    JOIN object_map_type omt_li ON li_o.object_type = omt_li.ocel_type
    AND omt_li.ocel_type_map = 'Line Item'
    JOIN lineitem li ON li.li_lineitemkey = li_o.ocel_id
),
create_orders AS (
  SELECT
    co.ocel_id AS co_event_id,
    co.ocel_time,
    o.o_orderkey
  FROM
    event_object eo_co
    JOIN event_createOrder co ON eo_co.ocel_event_id = co.ocel_id
    JOIN object o_o ON eo_co.ocel_object_id = o_o.ocel_id
    JOIN object_map_type omt_o ON o_o.object_type = omt_o.ocel_type
    AND omt_o.ocel_type_map = 'Order'
    JOIN orders o ON o.o_orderkey = o_o.ocel_id
)
SELECT
  'Unary Precedence: pick item - create order',
  pi.ocel_id,
  pi.ocel_time
FROM
  pick_items pi
  LEFT JOIN create_orders co ON pi.l_orderkey = co.o_orderkey
  AND pi.ocel_time > co.ocel_time
GROUP BY
  pi.ocel_id,
  pi.ocel_time
HAVING
  COUNT(co.co_event_id) != 1;

SELECT
  clock_timestamp();