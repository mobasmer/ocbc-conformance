-- query that verifies the FK beween event and event_type
-- Must be True
SELECT
  clock_timestamp();

SELECT
  COUNT(*) = 1 as event_to_event_type_fk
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
  AND child_column.attname = 'ocel_type';

-- get all events thate are different from the ones defined in the OCBC-models
-- Must be Empty
SELECT
  *
FROM
  event e
  LEFT JOIN event_map_type et ON et.ocel_type = e.ocel_type
WHERE
  et.ocel_type_map NOT IN (
    'Create Order',
    'Pick Item',
    'Wrap Item',
    'Deliver Items'
  );

SELECT
  clock_timestamp();