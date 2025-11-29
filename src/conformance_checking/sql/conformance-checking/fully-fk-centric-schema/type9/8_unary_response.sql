-- Nr. 8
-- wrap items must be followed exactly one deliver items
-- Return wrap item events, for which conditions are not met
SELECT
   clock_timestamp();

SELECT
   'Unary Response: wrap item - deliver items',
   wi.ocel_id,
   wi.ocel_time
FROM
   lineitem li
   JOIN event_wrapitem wi ON wi.ocel_object_id = li.li_lineitemkey
   LEFT JOIN event_deliveritems di ON di.ocel_object_id = li.d_deliverykey
   AND wi.ocel_time < di.ocel_time
GROUP BY
   wi.ocel_id,
   wi.ocel_time
HAVING
   COUNT(di.ocel_id) != 1;

SELECT
   clock_timestamp();