-- https://www.postgresql.org/docs/17/ddl-schemas.html
-- Checks that no other tables, that start with event_, except for the ones, which are defined, exist
SELECT
    clock_timestamp();

SELECT
    t.tablename
FROM
    pg_catalog.pg_tables t
WHERE
    t.schemaname = 'public'
    -- two percentage sign are need in order to interpret correctly in python
    AND t.tablename LIKE 'event_%%'
    AND t.tablename NOT IN (
        SELECT
            'event_createorder'
        UNION
        ALL
        SELECT
            'event_deliveritems'
        UNION
        ALL
        SELECT
            'event_pickitem'
        UNION
        ALL
        SELECT
            'event_wrapitem'
    );

SELECT
    clock_timestamp();