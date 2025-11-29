SELECT
  clock_timestamp();

SELECT
  COUNT(*) = 1 as object_to_object_type_fk
FROM
  pg_constraint fk
  JOIN pg_class child_table ON fk.conrelid = child_table.oid
  JOIN pg_namespace child_ns ON child_table.relnamespace = child_ns.oid
  and child_ns.nspname = current_schema()
  JOIN pg_class parent_table ON fk.confrelid = parent_table.oid
  JOIN pg_namespace parent_ns ON parent_table.relnamespace = parent_ns.oid
  and parent_ns.nspname = current_schema()
  JOIN pg_attribute child_column ON child_column.attrelid = fk.conrelid
WHERE
  fk.contype = 'f'
  AND child_table.relname = 'object'
  AND parent_table.relname = 'object_map_type'
  AND child_column.attname = 'object_type'
GROUP BY
  fk.conname,
  child_table.relname,
  parent_table.relname;

SELECT
  COUNT(*) = 1 as object_to_object_type_fk
FROM
  pg_constraint fk
  JOIN pg_class child_table ON fk.conrelid = child_table.oid
  JOIN pg_namespace child_ns ON child_table.relnamespace = child_ns.oid
  and child_ns.nspname = current_schema()
  JOIN pg_class parent_table ON fk.confrelid = parent_table.oid
  JOIN pg_namespace parent_ns ON parent_table.relnamespace = parent_ns.oid
  and parent_ns.nspname = current_schema()
  JOIN pg_attribute child_column ON child_column.attrelid = fk.conrelid
WHERE
  fk.contype = 'f'
  AND child_table.relname = 'event'
  AND parent_table.relname = 'event_map_type'
  AND child_column.attname = 'ocel_type'
GROUP BY
  fk.conname,
  child_table.relname,
  parent_table.relname;

-- every event refers to the right object type
SELECT
  eo.*
FROM
  event_object eo
  JOIN event e ON e.ocel_id = eo.ocel_event_id
  JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
  AND emt.ocel_type_map = 'Create Order'
  JOIN object o ON eo.ocel_object_id = o.ocel_id
  and eo.object_type = o.object_type
  JOIN object_map_type omt ON o.object_type = omt.ocel_type
WHERE
  omt.ocel_type_map != 'Order';

SELECT
  eo.*
FROM
  event_object eo
  JOIN event e ON e.ocel_id = eo.ocel_event_id
  JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
  AND (
    emt.ocel_type_map = 'Wrap Item'
    OR emt.ocel_type_map = 'Pick Item'
  )
  JOIN object o ON eo.ocel_object_id = o.ocel_id
  and eo.object_type = o.object_type
  JOIN object_map_type omt ON o.object_type = omt.ocel_type
WHERE
  omt.ocel_type_map != 'Line Item';

SELECT
  eo.*
FROM
  event_object eo
  JOIN event e ON e.ocel_id = eo.ocel_event_id
  JOIN event_map_type emt ON emt.ocel_type = e.ocel_type
  AND emt.ocel_type_map = 'Deliver Items'
  JOIN object o ON eo.ocel_object_id = o.ocel_id
  and eo.object_type = o.object_type
  JOIN object_map_type omt ON o.object_type = omt.ocel_type
WHERE
  omt.ocel_type_map != 'Delivery';

SELECT
  clock_timestamp();