-- every wrap item is precedded by exactly (single arrow) one pick item
-- unary precedence
SELECT
   clock_timestamp();

SELECT
   'Unary Precedence: wrap item - pick item',
   wi.ocel_id,
   wi.ocel_time
FROM
   lineitem li
   JOIN event_wrapitem wi ON wi.ocel_object_id = li.li_lineitemkey
   LEFT JOIN event_pickitem pi ON pi.ocel_object_id = li.li_lineitemkey
   AND wi.ocel_time > pi.ocel_time
GROUP BY
   wi.ocel_id,
   wi.ocel_time
HAVING
   COUNT(pi.ocel_id) != 1;

SELECT
   clock_timestamp();