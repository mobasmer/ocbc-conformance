-- Trigger function to enforce cardinality constraints on object-object relations
-- SET search_path TO cm_ocel_1gb;
CREATE OR REPLACE FUNCTION cm_ocel_1gb.bulk_check_object_object_cardinality() RETURNS trigger AS
$$
BEGIN
    -- always combine with check for non-existing object-object relations after transaction
    -- independent of newly inserted rows

    INSERT INTO experiments.violation_log(message)
    SELECT FORMAT(
                   'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %s',
                   oo.target_object_id, tgt.object_type, qualifier, src.object_type, COUNT(DISTINCT src.ocel_id))
    -- TODO FROM new_objects no JOIN ocbc.cm_ocel_1gb.object_object oo ON oo.target_object_id = no.ocel_id
    FROM cm_ocel_1gb.object tgt
             LEFT JOIN cm_ocel_1gb.object_object oo ON oo.target_object_id = tgt.ocel_id
             LEFT JOIN cm_ocel_1gb.object src ON oo.source_object_id = src.ocel_id
    -- WHERE no.object_type IN ('LINEITEM', 'ORDER', 'DELIVERY')
    GROUP BY oo.target_object_id, src.object_type, tgt.object_type, oo.qualifier
    HAVING CASE
               WHEN src.object_type = 'ORDER' AND tgt.object_type = 'LINEITEM' AND
                    oo.qualifier = 'CONTAINS' THEN COUNT(DISTINCT src.ocel_id) <> 1
               WHEN src.object_type = 'CUSTOMER' AND tgt.object_type = 'ORDER' AND oo.qualifier = 'PLACES'
                   THEN COUNT(DISTINCT src.ocel_id) <> 1
               WHEN src.object_type = 'PARTSUPP' AND tgt.object_type = 'LINEITEM' AND
                    oo.qualifier = 'SUPPLIES' THEN COUNT(DISTINCT src.ocel_id) <> 1
               WHEN src.object_type = 'CUSTOMER' AND tgt.object_type = 'DELIVERY' AND
                    oo.qualifier = 'RECEIVES' THEN COUNT(DISTINCT src.ocel_id) <> 1
               WHEN src.object_type = 'DELIVERY' AND tgt.object_type = 'LINEITEM' AND
                    oo.qualifier = 'DELIVERS' THEN COUNT(DISTINCT src.ocel_id) > 1
               END
    UNION
    SELECT FORMAT(
                   'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %s',
                   oo.source_object_id, src.object_type, qualifier, tgt.object_type, COUNT(DISTINCT tgt.ocel_id))
    --FROM  new_objects no JOIN ocbc.cm_ocel_1gb.object_object oo ON oo.source_object_id = no.ocel_id
    FROM object src
             LEFT JOIN ocbc.cm_ocel_1gb.object_object oo ON oo.source_object_id = src.ocel_id
             LEFT JOIN object tgt ON oo.target_object_id = tgt.ocel_id
    WHERE src.object_type IN ('ORDER', 'DELIVERY')
    GROUP BY oo.source_object_id, src.object_type, tgt.object_type, oo.qualifier
    HAVING
           CASE
               WHEN src.object_type = 'ORDER' AND tgt.object_type = 'LINEITEM' AND oo.qualifier = 'CONTAINS'
                   THEN COUNT(DISTINCT tgt.ocel_id) = 0
               WHEN src.object_type = 'DELIVERY' AND tgt.object_type = 'LINEITEM' AND oo.qualifier = 'DELIVERS'
                   THEN COUNT(DISTINCT tgt.ocel_id) = 0
               END;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_bulk_check_object_object_cardinality ON cm_ocel_1gb.object_object;
CREATE TRIGGER trg_bulk_check_object_object_cardinality
    AFTER INSERT
    ON object_object
    REFERENCING NEW TABLE AS new_oo_relations
    FOR EACH STATEMENT
EXECUTE FUNCTION cm_ocel_1gb.bulk_check_object_object_cardinality();



