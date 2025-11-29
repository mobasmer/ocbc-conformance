-- Nr6:
-- Every pick item sohuld be preceeded by precisely one (single arrow) create order event
-- Unary Precedence 
SELECT
  clock_timestamp();

SELECT
  'Unary Precedence: pick item - create order',
  pi.ocel_id,
  pi.ocel_time
FROM
  event_pickitem pi
  JOIN lineitem li ON li.li_lineitemkey = pi.ocel_object_id
  LEFT JOIN event_createorder co ON co.ocel_object_id = li.l_orderkey
  AND pi.ocel_time > co.ocel_time
GROUP BY
  pi.ocel_id,
  pi.ocel_time
HAVING
  COUNT(co.ocel_id) != 1;

SELECT
  clock_timestamp();