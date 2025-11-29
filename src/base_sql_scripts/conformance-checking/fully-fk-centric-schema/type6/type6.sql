-- The existence of the FK ensures only object of relaed calsses are considered
-- Same queries as Type Ptoblem 5
SELECT
    clock_timestamp();

SELECT
    fk.conname AS foreign_key_name,
    child_table.relname AS referencing_table,
    parent_table.relname AS referenced_table
FROM
    pg_constraint fk
    JOIN pg_class child_table ON fk.conrelid = child_table.oid
    JOIN pg_class parent_table ON fk.confrelid = parent_table.oid
    JOIN pg_attribute child_column ON child_column.attrelid = fk.conrelid
WHERE
    fk.contype = 'f'
    AND child_table.relname = 'event_createorder'
    AND parent_table.relname = 'orders'
    AND child_column.attname = 'ocel_object_id';

SELECT
    fk.conname AS foreign_key_name,
    child_table.relname AS referencing_table,
    parent_table.relname AS referenced_table
FROM
    pg_constraint fk
    JOIN pg_class child_table ON fk.conrelid = child_table.oid
    JOIN pg_class parent_table ON fk.confrelid = parent_table.oid
    JOIN pg_attribute child_column ON child_column.attrelid = fk.conrelid
WHERE
    fk.contype = 'f'
    AND child_table.relname = 'event_pickitem'
    AND parent_table.relname = 'lineitem'
    AND child_column.attname = 'ocel_object_id';

SELECT
    fk.conname AS foreign_key_name,
    child_table.relname AS referencing_table,
    parent_table.relname AS referenced_table
FROM
    pg_constraint fk
    JOIN pg_class child_table ON fk.conrelid = child_table.oid
    JOIN pg_class parent_table ON fk.confrelid = parent_table.oid
    JOIN pg_attribute child_column ON child_column.attrelid = fk.conrelid
WHERE
    fk.contype = 'f'
    AND child_table.relname = 'event_wrapitem'
    AND parent_table.relname = 'lineitem'
    AND child_column.attname = 'ocel_object_id';

SELECT
    fk.conname AS foreign_key_name,
    child_table.relname AS referencing_table,
    parent_table.relname AS referenced_table
FROM
    pg_constraint fk
    JOIN pg_class child_table ON fk.conrelid = child_table.oid
    JOIN pg_class parent_table ON fk.confrelid = parent_table.oid
    JOIN pg_attribute child_column ON child_column.attrelid = fk.conrelid
WHERE
    fk.contype = 'f'
    AND child_table.relname = 'event_deliveritems'
    AND parent_table.relname = 'delivery'
    AND child_column.attname = 'ocel_object_id';

SELECT
    clock_timestamp();