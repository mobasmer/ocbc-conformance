-- Check that every oject is linked to the object table through a composite key (id and object type)
SELECT
    clock_timestamp();

WITH all_object_instances AS (
    SELECT
        c.c_custkey AS ocel_id,
        c.object_type AS object_type
    FROM
        customer c
    UNION
    ALL
    SELECT
        ord.o_orderkey AS ocel_id,
        ord.object_type
    FROM
        orders ord
    UNION
    ALL
    SELECT
        p.p_partkey AS ocel_id,
        p.object_type
    FROM
        part p
    UNION
    ALL
    SELECT
        l.li_lineitemkey AS ocel_id,
        l.object_type
    FROM
        lineitem l
    UNION
    ALL
    SELECT
        d.d_deliverykey AS ocel_id,
        d.object_type
    FROM
        delivery d
)
SELECT
    eo.*
FROM
    event_object eo
    LEFT JOIN all_object_instances oi ON eo.ocel_object_id = oi.ocel_id
    AND eo.object_type = oi.object_type
WHERE
    oi.ocel_id IS NULL
    OR oi.object_type IS NULL;

SELECT
    clock_timestamp();