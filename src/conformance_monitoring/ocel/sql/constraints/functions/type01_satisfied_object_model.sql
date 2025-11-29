-- Trigger function to enforce cardinality constraints on object-object relations
-- SET search_path TO cm_ocel_1gb;
--
-- PREPARE oo_cardinality_on_oo_relation_check AS
--     SELECT oo.target_object_id, src.object_type AS src_object_type, tgt.object_type AS tgt_object_type, oo.qualifier, COUNT(*) AS cardinality_count
--               FROM ocbc.cm_ocel_1gb.object_object oo
--                        JOIN object src ON oo.source_object_id = src.ocel_id
--                        JOIN object tgt ON oo.target_object_id = tgt.ocel_id
--               -- WHERE oo.target_object_id IN (SELECT new_obj.target_object_id FROM new_oo_relations new_obj)
--               -- still need to check on complete relation object_object because need to consider existing relations as well
--               GROUP BY oo.target_object_id, src.object_type, tgt.object_type, oo.qualifier
--               HAVING
--                   CASE
--                     WHEN src.object_type = 'ORDER' AND tgt.object_type = 'LINEITEM' AND oo.qualifier = 'CONTAINS'
--                          THEN COUNT(*) <> 1
--                     WHEN src.object_type = 'CUSTOMER' AND tgt.object_type = 'ORDER' AND oo.qualifier = 'PLACES'
--                         THEN COUNT(*) <> 1
--                     WHEN src.object_type = 'DELIVERY' AND tgt.object_type = 'LINEITEM' AND oo.qualifier = 'DELIVERS'
--                         THEN COUNT(*) > 1
--                     WHEN src.object_type = 'PARTSUPP' AND tgt.object_type = 'LINEITEM' AND oo.qualifier = 'SUPPLIES'
--                         THEN COUNT(*) <> 1
--                     WHEN src.object_type = 'CUSTOMER' AND tgt.object_type = 'DELIVERY' AND oo.qualifier = 'RECEIVES'
--                         THEN COUNT(*) <> 1
--                     ELSE FALSE END;

CREATE OR REPLACE FUNCTION cm_ocel_1gb.bulk_check_object_object_cardinality() RETURNS void AS
$$
DECLARE
    violation RECORD;
BEGIN
    --     FOR violation IN oo_cardinality_on_oo_relation_check -- other direction (src object id) is checked during creation of object due to cardinalities in other direction
--     LOOP
--         RAISE NOTICE 'Cardinality constraint violated for target object ID % of type % with relation % to source object type %: count = %',
--                      violation.target_object_id, violation.tgt_object_type, violation.qualifier, violation.src_object_type,
--                      violation.cardinality_count;
--     END LOOP;

    -- also check for non-existing object-object relations
    --FOR violation IN (SELECT oo.target_object_id AS obj_id, tgt.object_type AS obj_type, src.object_type AS tgt_obj_type, oo.qualifier, COUNT(DISTINCT oo.source_object_id) AS cardinality_count
    INSERT INTO experiments.violation_log(message)
        (SELECT FORMAT(
                        'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %',
                        oo.target_object_id, tgt.object_type, qualifier, src.object_type, COUNT(*))
         FROM cm_ocel_1gb.object tgt
                  LEFT JOIN cm_ocel_1gb.object_object oo ON oo.target_object_id = tgt.ocel_id
                  LEFT JOIN cm_ocel_1gb.object src ON oo.source_object_id = src.ocel_id
         -- WHERE no.object_type IN ('LINEITEM', 'ORDER', 'DELIVERY')
         GROUP BY oo.target_object_id, src.object_type, tgt.object_type, oo.qualifier
         HAVING CASE
                    WHEN src.object_type = 'ORDER' AND tgt.object_type = 'LINEITEM' AND
                         oo.qualifier = 'CONTAINS' THEN COUNT(DISTINCT oo.source_object_id) <> 1
                    WHEN src.object_type = 'CUSTOMER' AND tgt.object_type = 'ORDER' AND oo.qualifier = 'PLACES'
                        THEN COUNT(DISTINCT oo.source_object_id) <> 1
                    WHEN src.object_type = 'PARTSUPP' AND tgt.object_type = 'LINEITEM' AND
                         oo.qualifier = 'SUPPLIES' THEN COUNT(DISTINCT oo.source_object_id) <> 1
                    WHEN src.object_type = 'CUSTOMER' AND tgt.object_type = 'DELIVERY' AND
                         oo.qualifier = 'RECEIVES' THEN COUNT(DISTINCT oo.source_object_id) <> 1
                    WHEN src.object_type = 'DELIVERY' AND tgt.object_type = 'LINEITEM' AND
                         oo.qualifier = 'DELIVERS' THEN COUNT(DISTINCT oo.source_object_id) > 1
                    END)
    UNION
    (
        --SELECT oo.source_object_id AS obj_id, src.object_type AS obj_type, tgt.object_type AS tgt_obj_type, oo.qualifier, COUNT(DISTINCT oo.target_object_id) AS cardinality_count
        --FROM  new_objects no JOIN ocbc.cm_ocel_1gb.object_object oo ON oo.source_object_id = no.ocel_id
        SELECT FORMAT(
                       'Cardinality constraint violated for target object ID %s of type %s with relation %s to source object type %s: count = %',
                       oo.source_object_id, src.object_type, qualifier, tgt.object_type, COUNT(DISTINCT tgt.ocel_id))
        FROM object src
                 LEFT JOIN ocbc.cm_ocel_1gb.object_object oo ON oo.source_object_id = src.ocel_id
                 LEFT JOIN object tgt ON oo.target_object_id = tgt.ocel_id
        WHERE src.object_type IN ('ORDER', 'DELIVERY')
        GROUP BY oo.source_object_id, src.object_type, tgt.object_type, oo.qualifier
        HAVING (
                   CASE
                       WHEN src.object_type = 'ORDER' AND tgt.object_type = 'LINEITEM' AND oo.qualifier = 'CONTAINS'
                           THEN COUNT(DISTINCT oo.target_object_id) = 0
                       WHEN src.object_type = 'DELIVERY' AND tgt.object_type = 'LINEITEM' AND oo.qualifier = 'DELIVERS'
                           THEN COUNT(DISTINCT oo.target_object_id) = 0
                       END
                   ));
    --LOOP
    --    RAISE NOTICE 'Cardinality constraint violated for target object ID % of type % with relation % to source object type %: count = %',
    --                 violation.obj_id, violation.obj_type, violation.qualifier, violation.tgt_obj_type, violation.cardinality_count;
    --END LOOP
    END;
$$ LANGUAGE plpgsql;




