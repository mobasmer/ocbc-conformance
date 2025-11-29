-- every pick item is followed by exactly one (single arrow) wrap item
-- Unary repsonse
SELECT
   clock_timestamp();

SELECT
   'Unary Response: pick item - wrap item' AS label,
   pi.ocel_id,
   pi.ocel_time
FROM
   lineitem li
   JOIN event_pickitem pi ON pi.ocel_object_id = li.li_lineitemkey
   LEFT JOIN event_wrapitem wi ON wi.ocel_object_id = li.li_lineitemkey
   AND pi.ocel_time < wi.ocel_time
GROUP BY
   pi.ocel_id,
   pi.ocel_time
HAVING
   COUNT(wi.ocel_id) != 1;

SELECT
   clock_timestamp();