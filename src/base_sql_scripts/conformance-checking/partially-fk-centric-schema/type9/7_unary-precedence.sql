-- every wrap item is precedded by exactly (single arrow) one pick item
-- unary precedence
SELECT
   clock_timestamp();

WITH filtered_lineitems AS (
   SELECT
      li.li_lineitemkey,
      o.ocel_id AS object_id,
      omt.ocel_type
   FROM
      lineitem li
      JOIN object o ON o.ocel_id = li.li_lineitemkey
      JOIN object_map_type omt ON omt.ocel_type = o.object_type
      AND omt.ocel_type_map = 'Line Item'
),
wrap_events AS (
   SELECT
      eo.ocel_object_id,
      eo.object_type,
      e.ocel_id AS ocel_id,
      e.ocel_time AS ocel_time
   FROM
      event_object eo
      JOIN event_WrapItem e ON e.ocel_id = eo.ocel_event_id
),
pick_events AS (
   SELECT
      eo.ocel_object_id,
      eo.object_type,
      e.ocel_id AS ocel_id,
      e.ocel_time AS ocel_time
   FROM
      event_object eo
      JOIN event_pickItem e ON e.ocel_id = eo.ocel_event_id
)
SELECT
   'Unary Precedence: wrap item - pick item',
   wi.ocel_id,
   wi.ocel_time
FROM
   filtered_lineitems li
   JOIN wrap_events wi ON wi.ocel_object_id = li.object_id
   AND wi.object_type = li.ocel_type
   LEFT JOIN pick_events pi ON pi.ocel_object_id = li.object_id
   AND pi.object_type = li.ocel_type
   AND wi.ocel_time > pi.ocel_time
GROUP BY
   wi.ocel_id,
   wi.ocel_time
HAVING
   COUNT(pi.ocel_id) != 1;

SELECT
   clock_timestamp();