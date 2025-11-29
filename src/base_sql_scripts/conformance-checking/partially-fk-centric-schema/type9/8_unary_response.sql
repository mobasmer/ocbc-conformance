-- Nr. 8
-- wrap items must be followed exactly one deliver items
-- Return wrap item events, for which conditions are not met
SELECT
   clock_timestamp();

WITH wrap_items AS (
   SELECT
      pi.ocel_id AS ocel_id,
      pi.ocel_time,
      li.d_deliverykey
   FROM
      event_object eo_li
      JOIN event_wrapItem pi ON eo_li.ocel_event_id = pi.ocel_id
      JOIN object li_o ON eo_li.ocel_object_id = li_o.ocel_id
      JOIN object_map_type omt_li ON li_o.object_type = omt_li.ocel_type
      AND omt_li.ocel_type_map = 'Line Item'
      JOIN lineitem li ON li.li_lineitemkey = li_o.ocel_id
),
deliver_items AS (
   SELECT
      pi.ocel_id AS di_event_id,
      pi.ocel_time,
      d.d_deliverykey
   FROM
      event_object eo_li
      JOIN event_DeliverItems pi ON eo_li.ocel_event_id = pi.ocel_id
      JOIN object d_o ON eo_li.ocel_object_id = d_o.ocel_id
      JOIN object_map_type omt_li ON d_o.object_type = omt_li.ocel_type
      AND omt_li.ocel_type_map = 'Delivery'
      JOIN delivery d ON d.d_deliverykey = d_o.ocel_id
)
SELECT
   'Unary Response: wrap item - delivery items',
   wi.ocel_id,
   wi.ocel_time
FROM
   wrap_items wi
   LEFT JOIN deliver_items di ON wi.d_deliverykey = di.d_deliverykey
   AND wi.ocel_time < di.ocel_time
GROUP BY
   wi.ocel_id,
   wi.ocel_time
HAVING
   COUNT(di.di_event_id) != 1;

SELECT
   clock_timestamp();