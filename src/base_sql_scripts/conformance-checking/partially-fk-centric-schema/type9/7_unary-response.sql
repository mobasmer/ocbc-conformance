-- every pick item is followed by exactly one (single arrow) wrap item
-- Unary repsonse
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
pick_events AS (
   SELECT
      eo.ocel_object_id,
      eo.object_type,
      e.ocel_id AS ocel_id,
      e.ocel_time AS ocel_time
   FROM
      event_object eo
      JOIN event_pickItem e ON e.ocel_id = eo.ocel_event_id
),
wrap_events AS (
   SELECT
      eo.ocel_object_id,
      eo.object_type,
      e.ocel_id AS ocel_id,
      e.ocel_time AS ocel_time
   FROM
      event_object eo
      JOIN event_wrapItem e ON e.ocel_id = eo.ocel_event_id
)
SELECT
   'Unary Response: pick item - wrap item' AS label,
   pi.ocel_id,
   pi.ocel_time
FROM
   filtered_lineitems li
   JOIN pick_events pi ON pi.ocel_object_id = li.object_id
   AND pi.object_type = li.ocel_type
   LEFT JOIN wrap_events wi ON wi.ocel_object_id = li.object_id
   AND wi.object_type = li.ocel_type
   AND pi.ocel_time < wi.ocel_time
GROUP BY
   pi.ocel_id,
   pi.ocel_time
HAVING
   -- correct, beucase LEFT JOIN 
   COUNT(wi.ocel_id) != 1;

SELECT
   clock_timestamp();