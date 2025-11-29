CREATE OR REPLACE FUNCTION cm_ocel_1gb.prepare_behavioral_constraint(constraint_type VARCHAR,
                                                         ref_event_table_name VARCHAR, target_event_table_name VARCHAR,
                                                         vshape BOOLEAN)
    RETURNS void AS
$$
DECLARE
    query           TEXT;
    constraint_name TEXT;
BEGIN
    constraint_name :=
            CONCAT(ref_event_table_name, '_', replace(constraint_type, ' ', '_'), '_', target_event_table_name);
    IF vshape THEN
        query := format(
                $sql$
            PREPARE %I(varchar, varchar) AS
            WITH intermediary AS (
                SELECT
                    o.ocel_id
                FROM object o
                     JOIN object_map_type omt ON o.object_type = omt.ocel_type
                WHERE omt.ocel_type_map = $1
            ),
            target_events AS (
               SELECT
                  eo.ocel_object_id,
                  e.ocel_id AS ocel_id,
                  e.ocel_time AS ocel_time
               FROM
                  event_object eo
                  JOIN %I.%I e ON e.ocel_id = eo.ocel_event_id
            )
            SELECT ref.ocel_id, COUNT(DISTINCT tar.ocel_id) AS target_event_count
            FROM %I.%I ref
                LEFT JOIN event_object eo ON ref.ocel_id = eo.ocel_event_id
                LEFT JOIN intermediary i ON i.ocel_id = eo.ocel_object_id
                LEFT JOIN target_events tar ON i.ocel_id = tar.ocel_object_id
           WHERE tar.ocel_id IS NULL OR
                    CASE
                        WHEN $2 LIKE %L THEN ref.ocel_time > tar.ocel_time
                        WHEN $2 LIKE %L THEN ref.ocel_time < tar.ocel_time
                        ELSE True END
           GROUP BY ref.ocel_id
           HAVING CASE
                    WHEN $2 LIKE %L THEN COUNT(DISTINCT tar.ocel_id) <> 1
                    WHEN $2 LIKE %L THEN COUNT(DISTINCT tar.ocel_id) > 0
                    ELSE COUNT(DISTINCT tar.ocel_id) = 0 END;
            $sql$,
                 constraint_name,
                'cm_ocel_1gb', target_event_table_name,
                'cm_ocel_1gb', ref_event_table_name,
                '%Precedence',
                '%Response',
                'Unary%',
                'Non%');
    ELSE
        -- TODO: use qualifier! to distinguish when direction of oo relation is ambiguous! that should generalize it safely!
        query := format(
                $sql$
            PREPARE %I (varchar, varchar, varchar, varchar) AS
             WITH object_pairs AS (
                SELECT
                    oo.source_object_id AS source_object,
                    oo.target_object_id AS target_object
                FROM
                    object_object oo
                    JOIN object o1 ON oo.source_object_id = o1.ocel_id
                    JOIN object_map_type omt1 ON omt1.ocel_type = o1.object_type
                    JOIN object o2 ON oo.target_object_id = o2.ocel_id
                    JOIN object_map_type omt2 ON omt2.ocel_type = o2.object_type
                WHERE (omt1.ocel_type_map = $1 AND omt2.ocel_type_map = $2) OR (omt1.ocel_type_map = $2 AND omt2.ocel_type_map = $1) AND oo.qualifier = $3
            ),
                target_events AS (
                    SELECT
                        tar.ocel_id,
                        tar.ocel_time,
                        eo.ocel_object_id
                    FROM
                        event_object eo
                        JOIN %I.%I tar ON tar.ocel_id = eo.ocel_event_id
            )
            SELECT ref.ocel_id, COUNT(DISTINCT tar.ocel_id) AS target_event_count
            FROM %I.%I ref
                LEFT JOIN event_object eo1 ON ref.ocel_id = eo1.ocel_event_id
                LEFT JOIN object_pairs op ON eo1.ocel_object_id = op.source_object OR eo1.ocel_object_id = op.target_object
                LEFT JOIN target_events tar ON tar.ocel_object_id = op.target_object OR tar.ocel_object_id = op.source_object
           WHERE tar.ocel_id IS NULL OR
                    CASE
                        WHEN $4 LIKE %L THEN ref.ocel_time > tar.ocel_time
                        WHEN $4 LIKE %L THEN ref.ocel_time < tar.ocel_time
                        ELSE True END
           GROUP BY ref.ocel_id
           HAVING CASE
                    WHEN $4 LIKE %L THEN COUNT(DISTINCT tar.ocel_id) <> 1
                    WHEN $4 LIKE %L THEN COUNT(DISTINCT tar.ocel_id) > 0
                    ELSE COUNT(DISTINCT tar.ocel_id) = 0 END
            ;$sql$,
            -- TODO: CHECK!1!1 whether for event_id only or in conjunction with objects
                constraint_name,
                'cm_ocel_1gb', target_event_table_name,
                'cm_ocel_1gb', ref_event_table_name,
                '%Precedence',
                '%Response',
                'Unary%',
                'Non%'
                 );
    END IF;

    EXECUTE query;
END;
$$ LANGUAGe plpgsql;

CREATE OR REPLACE FUNCTION cm_ocel_1gb.run_dynamic(sql text)
RETURNS SETOF RECORD AS $$
BEGIN
    RETURN QUERY EXECUTE sql;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION cm_ocel_1gb.run_behavioral_constraint_check(constraint_type VARCHAR,
                                                           ref_object_type VARCHAR, target_object_type VARCHAR,
                                                           ref_event_table_name VARCHAR,
                                                           target_event_table_name VARCHAR,
                                                           qualifier VARCHAR DEFAULT NULL)
    --triggered_on_ref BOOLEAN)
    RETURNS void AS
$$
DECLARE
    --violation               RECORD;
    query                   TEXT;
    prepared_statement_name TEXT;
BEGIN
    --ref_event_table_name := CASE
    --    WHEN triggered_on_ref THEN 'new_events'
    --    ELSE ref_event_table_name END;

    --target_event_table_name := CASE
    --    WHEN !triggered_on_ref THEN 'new_events'
    --    ELSE ref_event_table_name END;
    prepared_statement_name :=
            CONCAT(ref_event_table_name, '_', replace(constraint_type, ' ', '_'), '_', target_event_table_name);

    IF target_object_type IS NULL THEN
        query := format('EXECUTE %I(%L, %L)', prepared_statement_name, ref_object_type, constraint_type);

        INSERT INTO experiments.violation_log(message)
        SELECT CASE
                   WHEN (constraint_type = 'Precedence' OR constraint_type = 'Unary Precedence') AND
                        violation.target_event_count = 0 THEN
                       FORMAT(
                               'Permanent Violation %s -->>o %s: Event ID %s has 0 target events linked occurring before it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id)
                   WHEN (constraint_type = 'Unary Precedence' AND violation.target_event_count > 1) THEN
                       FORMAT(
                               'Permanent Violation of %s -->o %s: Event ID %s has %s target events linked occurring before it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN constraint_type = 'Non Precedence' AND violation.target_event_count > 0 THEN
                       FORMAT(
                               'Permanent Violation of %s -x->o %s: Event ID %s has %s target events linked occurring before it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN (constraint_type = 'Response' OR constraint_type = 'Unary Response') AND
                        violation.target_event_count = 0 THEN
                       FORMAT(
                               'Temporary Violation %s o-->> %s: Event ID %s has 0 target events linked occurring after it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id)
                   WHEN (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                       FORMAT(
                               'Permanent Violation of %s o--> %s: Event ID %s has %s target events linked occurring after it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN (constraint_type = 'Non Response' AND violation.target_event_count > 0) THEN
                       FORMAT(
                               'Permanent Violation of %s o-x-> %s: Event ID %s has %s target events linked occurring after it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN constraint_type = 'Cooccurrence' AND violation.target_event_count < 1 THEN
                       FORMAT('Temporary Violation of Cooccurrence %s o--o %s: Event ID %s has %s target events linked.',
                              ref_event_table_name, target_event_table_name, violation.ocel_id,
                              violation.target_event_count)
                   WHEN constraint_type = 'Non Cooccurrence' AND violation.target_event_count <> 0 THEN
                       FORMAT(
                               'Permanent Violation of Non Cooccurrence %s o-x-o %s: Event ID %s has %s target events linked.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   END
        FROM run_dynamic(query) AS violation(ocel_id uuid, target_event_count bigint);
    ELSE
        query := format('EXECUTE %I(%L, %L, %L, %L)', prepared_statement_name, ref_object_type, target_object_type,
                        qualifier, constraint_type);
        --EXECUTE query INTO violation;

        INSERT INTO experiments.violation_log(message)
        SELECT CASE
                   WHEN (constraint_type = 'Precedence' OR constraint_type = 'Unary Precedence') AND
                        violation.target_event_count = 0 THEN
                       FORMAT(
                               'Permanent Violation %s -->>o %s: Event ID %s has 0 target events linked occurring before it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id)
                   WHEN (constraint_type = 'Unary Precedence' AND violation.target_event_count > 1) THEN
                       FORMAT(
                               'Permanent Violation of %s -->o %s: Event ID %s has %s target events linked occurring before it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN constraint_type = 'Non Precedence' AND violation.target_event_count > 0 THEN
                       FORMAT(
                               'Permanent Violation of %s -x->o %s: Event ID %s has %s target events linked occurring before it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN (constraint_type = 'Response' OR constraint_type = 'Unary Response') AND
                        violation.target_event_count = 0 THEN
                       FORMAT(
                               'Temporary Violation %s o-->> %s: Event ID %s has 0 target events linked occurring after it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id)
                   WHEN (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                       FORMAT(
                               'Permanent Violation of %s o--> %s: Event ID %s has %s target events linked occurring after it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN (constraint_type = 'Non Response' AND violation.target_event_count > 0) THEN
                       FORMAT(
                               'Permanent Violation of %s o-x-> %s: Event ID %s has %s target events linked occurring after it.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   WHEN constraint_type = 'Cooccurrence' AND violation.target_event_count < 1 THEN
                       FORMAT('Temporary Violation of Cooccurrence %s o--o %s: Event ID %s has %s target events linked.',
                              ref_event_table_name, target_event_table_name, violation.ocel_id,
                              violation.target_event_count)
                   WHEN constraint_type = 'Non Cooccurrence' AND violation.target_event_count <> 0 THEN
                       FORMAT(
                               'Permanent Violation of Non Cooccurrence %s o-x-o %s: Event ID %s has %s target events linked.',
                               ref_event_table_name, target_event_table_name, violation.ocel_id,
                               violation.target_event_count)
                   END
        FROM run_dynamic(query) AS violation(ocel_id uuid, target_event_count bigint);
    END IF;
END;
$$ LANGUAGE plpgsql;

DO
$$
    BEGIN
        PERFORM cm_ocel_1gb.prepare_behavioral_constraint('Unary Precedence',
                                                          'event_wrapitem', 'event_pickitem', True);
        PERFORM cm_ocel_1gb.prepare_behavioral_constraint('Unary Response',
                                                          'event_pickitem', 'event_wrapitem', True);
        PERFORM cm_ocel_1gb.prepare_behavioral_constraint('Unary Precedence',
                                                          'event_pickitem', 'event_createorder', False);
        PERFORM cm_ocel_1gb.prepare_behavioral_constraint('Response',
                                                          'event_createorder', 'event_pickitem', False);

        PERFORM cm_ocel_1gb.prepare_behavioral_constraint('Precedence',
                                                          'event_deliveritems', 'event_wrapitem', False);
        PERFORM cm_ocel_1gb.prepare_behavioral_constraint('Unary Response',
                                                          'event_wrapitem', 'event_deliveritems', False);

    END;
$$ LANGUAGE plpgsql;



CREATE OR REPLACE FUNCTION cm_ocel_1gb.run_behavioral_constraints()
    RETURNS void AS
$$
BEGIN
    PERFORM cm_ocel_1gb.run_behavioral_constraint_check('Unary Precedence',
                                            'Line Item', 'Orders', 'event_pickitem', 'event_createorder', 'CONTAINS');
    PERFORM cm_ocel_1gb.run_behavioral_constraint_check('Response',
                                            'Orders', 'Line Item', 'event_createorder', 'event_pickitem', 'CONTAINS');
    PERFORM cm_ocel_1gb.run_behavioral_constraint_check('Unary Precedence',
                                            'Line Item', NULL, 'event_wrapitem', 'event_pickitem', NULL);
    PERFORM cm_ocel_1gb.run_behavioral_constraint_check('Unary Response',
                                            'Line Item', NULL, 'event_pickitem', 'event_wrapitem', NULL);
    PERFORM cm_ocel_1gb.run_behavioral_constraint_check('Precedence',
                                            'Delivery', 'Line Item', 'event_deliveritems', 'event_wrapitem',
                                            'DELIVERS');
    PERFORM cm_ocel_1gb.run_behavioral_constraint_check('Unary Response',
                                            'Line Item', 'Delivery', 'event_wrapitem', 'event_deliveritems',
                                            'DELIVERS');
END;
$$ LANGUAGE plpgsql;
