import logging

logging.basicConfig(level=logging.DEBUG)

# TODO: save queries to sql script instead of executing directly (save table insertions into constraint definitions as well)
def define_response_constraint(cursor, ref_activity, target_activity, object_types, variant):
    assert variant in ['Unary Response', 'Response',
                       'Non-Response'], "This response variant is not supported. Use 'Unary Response', 'Response', or 'Non-Response'."
    mapping = {'Response': 1, 'Unary Response': 2, 'Non-Response': 3}
    var_name = f"{variant.replace(" ", "_")}_" if variant else ""
    # func_name = f"trg_check_{var_name}response_{target_activity.replace(' ', '')}_after_{ref_activity.replace(' ', '')}"
    trg_name = f"trg_{var_name}{ref_activity.replace(' ', '')}"

    ref_activity_ocel_type = __get_event_table_name(cursor, ref_activity)
    target_activity_ocel_type = __get_event_table_name(cursor, target_activity)
    logging.debug(f"Defined response constraint {ref_activity_ocel_type} to {target_activity_ocel_type}")

    ref_event_table_name = "event_" + ref_activity_ocel_type
    target_event_table_name = "event_" + target_activity_ocel_type

    default_state = 1 if variant == 'Non-Response' else 2
    ref_object_type = object_types[0]
    target_object_type = None if len(object_types) == 1 else object_types[1]
    logging.debug(f"Defined response constraint {ref_object_type} to {target_object_type}")

    ref_object_ocel_type = __get_object_type_table_name(cursor, ref_object_type)
    target_object_ocel_type = __get_object_type_table_name(cursor, target_object_type) if target_object_type is not None else None
    logging.debug(f"Got ocel types for object types ref ot {ref_object_ocel_type} and target ot {target_object_ocel_type}")

    constraint_id = __define_response_constraint_definition(cursor, ref_activity_ocel_type, ref_object_ocel_type, target_activity_ocel_type,
                                                            target_object_ocel_type, mapping[variant])


    query = __get_response_activation_query(ref_event_table_name, ref_object_ocel_type, constraint_id, f"{trg_name}_activation",
                                            default_state)
    logging.log(logging.DEBUG, query)
    cursor.execute(query)


    #query = __get_response_target_query(target_event_table_name, target_activity, object_types[0], trg_name)
    query = __get_response_target_trigger(f"{trg_name}_target", target_event_table_name)

    logging.log(logging.DEBUG, query)
    cursor.execute(query)

    return trg_name, query


def define_precendence_trigger_variant(cursor, ref_activity, target_activity, object_types, precedence_variant):
        var_name = f"{precedence_variant.replace(" ", "_")}_" if precedence_variant else ""
        func_name = f"trg_check_{var_name}_{target_activity.replace(' ', '')}_before_{ref_activity.replace(' ', '')}"
        trg_name = f"trg_{var_name}precedence_{ref_activity.replace(' ', '')}"

        ref_activity_ocel_type = __get_event_table_name(cursor, ref_activity)
        target_activity_ocel_type = __get_event_table_name(cursor, target_activity)

        ref_event_table_name = "event_" + ref_activity_ocel_type
        target_event_table_name = "event_" + target_activity_ocel_type

        if precedence_variant == 'Unary Precedence':
                condition = '1 <>'
                violation_msg = f'Unary precedence violation: {target_activity} -->o {ref_activity}, {ref_activity} event %s at time %s has no or more than one preceding {target_activity} event (count: %s)'
        elif precedence_variant == 'Non-Precedence':
                condition = '0 <'
                violation_msg = f'Non-Precedence violation: {target_activity} -x->o {ref_activity}, {ref_activity} event %s at time %s has at least one preceding {target_activity} event (count: %ss)'
        else:
                condition = '0 ='
                violation_msg = f'Precedence violation: {target_activity} -->>o {ref_activity}, {ref_activity} event %s at time %s has no preceding {target_activity} event (count: %ss)'

        if len(object_types) == 1:
                query = __get_precedence_query_vshape(object_types[0], condition, func_name, trg_name, ref_event_table_name, target_event_table_name, violation_msg)
        elif len(object_types) == 2:
                query = __get_precedence_query_ushape(object_types[0], object_types[1], condition, func_name, trg_name, ref_event_table_name, target_event_table_name, violation_msg)
        else:
                raise ValueError("Only one or two object types are supported for precedence constraints.")

        logging.log(logging.DEBUG, query)
        cursor.execute(query)

        return trg_name, query

def define_coexistence_constraint(cursor, ref_activity, target_activity, object_types, variant):
    assert variant in ['Non-Coexistence', 'Coexistence'], "Variant must be 'Non-Coexistence', or 'Coexistence'"

    queries = {}

    query, trg_name = define_precendence_trigger_variant(cursor, ref_activity, target_activity, object_types, variant)
    queries[trg_name] = query
    cursor.execute(query)

    query, trg_name = define_precendence_trigger_variant(cursor, target_activity, ref_activity, object_types, variant)
    queries[trg_name] = query
    cursor.execute(query)

    return queries

def __get_precedence_query_vshape(object_type, condition, func_name, trg_name, ref_event_table_name, target_event_table_name, violation_msg):
        logging.log(logging.DEBUG, f"Generating v-shape precedence query for object type {object_type} with condition {condition}")
        query = f""" CREATE OR REPLACE FUNCTION cm_ocel_1gb.{func_name}() 
                            RETURNS TRIGGER AS $$ 
                            DECLARE
                                count_prev_events INTEGER;
                            BEGIN 
                                SELECT COUNT(*) INTO count_prev_events
                                FROM cm_ocel_1gb.event_object eo1
                                    JOIN cm_ocel_1gb.object o ON eo1.ocel_object_id = o.ocel_id
                                    JOIN cm_ocel_1gb.object_map_type omt ON o.object_type = omt.ocel_type
                                    JOIN cm_ocel_1gb.event_object eo2 ON eo1.ocel_object_id = eo2.ocel_object_id
                                    JOIN cm_ocel_1gb.{target_event_table_name} e ON eo2.ocel_event_id = e.ocel_id
                                WHERE eo1.ocel_event_id = NEW.ocel_id AND omt.ocel_type_map = '{object_type}' AND e.ocel_time < NEW.ocel_time;
                                
                                IF {condition} count_prev_events THEN
                                    INSERT INTO experiments.violation_log(message)
                                    VALUES(FORMAT('{violation_msg}', NEW.ocel_id, NEW.ocel_time, count_prev_events));
                                END IF;

                                RETURN NEW;
                            END;
                            $$ LANGUAGE plpgsql;

                            CREATE CONSTRAINT TRIGGER {trg_name}
                            AFTER INSERT ON cm_ocel_1gb.{ref_event_table_name}
                            DEFERRABLE INITIALLY DEFERRED
                            FOR EACH ROW
                            EXECUTE FUNCTION cm_ocel_1gb.{func_name}();"""
        return query

def __get_precedence_query_ushape(ref_object_type, target_object_type, condition, func_name, trg_name, ref_event_table_name, target_event_table_name, violation_msg):
        logging.log(logging.DEBUG,
                f"Generating v-shape precedence query for object type {target_object_type} with condition {condition}")
        query = f""" CREATE OR REPLACE FUNCTION cm_ocel_1gb.{func_name}() 
                    RETURNS TRIGGER AS $$ 
                    DECLARE
                        count_prev_events INTEGER;
                    BEGIN 
                        WITH object_pairs AS (
                        SELECT
                            oo.source_object_id AS source_object,
                            oo.target_object_id AS target_object
                        FROM
                            cm_ocel_1gb.object_object oo
                            JOIN cm_ocel_1gb.object o1 ON oo.source_object_id = o1.ocel_id
                            JOIN cm_ocel_1gb.object_map_type omt1 ON omt1.ocel_type = o1.object_type
                            JOIN cm_ocel_1gb.object o2 ON oo.target_object_id = o2.ocel_id
                            JOIN cm_ocel_1gb.object_map_type omt2 ON omt2.ocel_type = o2.object_type
                        WHERE (omt1.ocel_type_map = '{ref_object_type}' AND omt2.ocel_type_map = '{target_object_type}') OR (omt1.ocel_type_map = '{target_object_type}' AND omt2.ocel_type_map = '{ref_object_type}')),
                        target_events AS (
                            SELECT
                                tar.ocel_id,
                                tar.ocel_time,
                                eo.ocel_object_id
                            FROM
                                cm_ocel_1gb.event_object eo
                                JOIN cm_ocel_1gb.{target_event_table_name} tar ON tar.ocel_id = eo.ocel_event_id)
                        SELECT COUNT(*) INTO count_prev_events 
                        FROM  (SELECT * FROM cm_ocel_1gb.event_object WHERE eo1.ocel_event_id = NEW.ocel_id ) eo1
                                 JOIN object_pairs op ON eo1.ocel_object_id = op.source_object OR eo1.ocel_object_id = op.target_object
                                 JOIN target_events tar ON tar.ocel_object_id = op.target_object OR tar.ocel_object_id = op.source_object
                           WHERE tar.ocel_time < NEW.ocel_time;
                           
                        IF {condition} count_prev_events THEN
                            INSERT INTO experiments.violation_log(message)
                                    VALUES(FORMAT('{violation_msg}', NEW.ocel_id, NEW.ocel_time, count_prev_events));
                        END IF;

                        RETURN NEW;
                    END;
                    $$ LANGUAGE plpgsql;

                    CREATE CONSTRAINT TRIGGER {trg_name}
                    AFTER INSERT ON cm_ocel_1gb.{ref_event_table_name}
                    DEFERRABLE INITIALLY DEFERRED
                    FOR EACH ROW
                    EXECUTE FUNCTION cm_ocel_1gb.{func_name}();"""

        return query



def define_constraint_insertion_function(cursor):
    # needs to be called only once, then used in every definition of a new constraint
    query = f"""
            CREATE OR REPLACE FUNCTION cm_ocel_1gb.insert_response_constraint_definition(
                p_target_activity VARCHAR,
                p_reference_activity VARCHAR,
                p_target_object_type VARCHAR,
                p_reference_object_type VARCHAR,
                p_constraint_variant INTEGER
            ) RETURNS INTEGER AS $$
            DECLARE
                new_id INTEGER;
            BEGIN
                INSERT INTO cm_ocel_1gb.response_constraint_definition (
                    reference_activity,
                    target_activity,
                    reference_object_type,
                    target_object_type,
                    constraint_variant
                ) VALUES (
                    p_reference_activity,
                    p_target_activity,
                    p_reference_object_type,
                    p_target_object_type,
                    p_constraint_variant
                ) RETURNING id INTO new_id;
                RETURN new_id;
            END;
            $$ LANGUAGE plpgsql;
        """

    logging.log(logging.DEBUG, query)
    cursor.execute(query)

    query = f"""
            CREATE OR REPLACE FUNCTION cm_ocel_1gb.insert_response_constraint_status_for_ref_event() RETURNS trigger AS $$
            DECLARE
                p_reference_object INTEGER;
                p_ref_object_type VARCHAR;
                p_response_constraint_id INTEGER; 
                p_default_state INTEGER;
            BEGIN
            
                SELECT TG_ARGV[0]::VARCHAR INTO p_ref_object_type;
                SELECT TG_ARGV[1]::INTEGER INTO p_response_constraint_id;
                SELECT TG_ARGV[2]::INTEGER INTO p_default_state;
                
                FOR p_reference_object IN
                    SELECT ocel_object_id 
                    FROM cm_ocel_1gb.event_object JOIN cm_ocel_1gb.object o ON event_object.ocel_object_id = o.ocel_id 
                    WHERE ocel_event_id = NEW.ocel_id AND o.object_type = p_ref_object_type
                LOOP 
                    INSERT INTO cm_ocel_1gb.response_constraint_status (
                        reference_event,
                        reference_object,
                        constraint_def,
                        target_event_count,
                        state
                    ) VALUES (
                        NEW.ocel_id,
                        p_reference_object,
                        p_response_constraint_id,
                        0,
                        p_default_state 
                    );
                END LOOP;
            RETURN NEW;
            END;
            $$ LANGUAGE plpgsql;"""

    # query = f"""
    #     CREATE OR REPLACE FUNCTION insert_response_constraint_status_for_ref_event(
    #         p_ref_object_type VARCHAR,
    #         p_response_constraint_id INTEGER,
    #         p_default_state INTEGER
    #         ) RETURNS trigger AS $$
    #     DECLARE
    #         p_reference_object INTEGER;
    #     BEGIN
    #         SELECT ocel_object_id INTO p_reference_object
    #         FROM event_object JOIN object o ON event_object.ocel_object_id = o.ocel_id JOIN object_map_type omt ON o.object_type = omt.ocel_type
    #         WHERE ocel_event_id = NEW.ocel_id AND omt.ocel_type_map = p_ref_object_type;
    #
    #         INSERT INTO response_constraint_status (
    #             reference_event,
    #             reference_object,
    #             constraint_def,
    #             target_event_count,
    #             state
    #         ) VALUES (
    #             NEW.ocel_id,
    #             p_reference_object,
    #             p_response_constraint_id,
    #             0,
    #             p_default_state
    #         );
    #     END;
    #     $$ LANGUAGE plpgsql;"""

    logging.log(logging.DEBUG, query)
    cursor.execute(query)

    query = f"""
        CREATE OR REPLACE FUNCTION cm_ocel_1gb.event_insert_trigger_fn()
        RETURNS TRIGGER AS $$
        BEGIN
        
        WITH affected_active_constraints AS ( -- for the new event, find all affected active constraints / reference events 
            SELECT DISTINCT rcs.id, cd.constraint_variant, rcs.target_event_count
            FROM cm_ocel_1gb.event e JOIN cm_ocel_1gb.event_object eo ON e.ocel_id = eo.ocel_event_id
                JOIN cm_ocel_1gb.object o ON eo.ocel_object_id = o.ocel_id,
                cm_ocel_1gb.response_constraint_status rcs
                JOIN cm_ocel_1gb.response_constraint_definition cd ON rcs.constraint_def = cd.id
            WHERE e.ocel_id = NEW.ocel_id AND e.ocel_type = cd.target_activity 
                    AND rcs.state IN (1,2) AND -- only active constraints
                    CASE 
                    WHEN cd.target_object_type IS NULL THEN rcs.reference_object = o.ocel_id
                    WHEN cd.target_object_type IS NOT NULL THEN  (o.object_type = cd.target_object_type AND EXISTS (SELECT 1
                                    FROM cm_ocel_1gb.object_object oo
                                    WHERE (oo.source_object_id = rcs.reference_object AND oo.target_object_id = o.ocel_id)
                                            OR (oo.source_object_id = o.ocel_id AND oo.target_object_id = rcs.reference_object)))
                    END 
        ), updated_active_constraints AS (
        UPDATE cm_ocel_1gb.response_constraint_status AS rcs 
        SET target_event_count = rcs.target_event_count + 1,
            state = CASE 
                        WHEN aac.constraint_variant = 1 THEN 3 -- response -> permanently satisfied
                        WHEN aac.constraint_variant = 2 AND aac.target_event_count = 0 THEN 1 -- unary response -> temporarily satisfied
                        WHEN aac.constraint_variant = 2 AND aac.target_event_count >= 1 THEN 4 -- unary response -> permanently violated
                        WHEN aac.constraint_variant = 3 THEN 4 END -- non response -> permanently violated
        FROM affected_active_constraints aac
        WHERE rcs.id = aac.id
        RETURNING * )
        INSERT INTO experiments.violation_log(message)
        SELECT CASE 
                WHEN cd.constraint_variant = 2 THEN FORMAT('Permanent violation of unary response constraint for ref event %s', rel.reference_event)
                WHEN cd.constraint_variant = 3 THEN FORMAT('Permanent violation of non response constraint for ref event %s', rel.reference_event) 
                ELSE format('non noll, which constraint do we have here %s', cd.constraint_variant)END
        FROM updated_active_constraints rel JOIN response_constraint_definition cd ON rel.constraint_def = cd.id
        WHERE rel.state = 4; -- permanently violated
        
        -- DELETE FROM response_constraint_status AS rcs 
        -- WHERE rcs.state = 3 OR rcs.state = 4; -- permanently satisfied or permanently violated
        
--         FOR rel IN
--             SELECT rcs.id, cd.constraint_variant, rcs.target_event_count
--             FROM event e JOIN event_object eo ON e.ocel_id = eo.ocel_event_id
--                 JOIN object o ON eo.ocel_object_id = o.ocel_id,
--                 response_constraint_status rcs
--                 JOIN response_constraint_definition cd ON rcs.constraint_def = cd.id
--             WHERE eo.ocel_event_id = NEW.ocel_id AND e.ocel_type = cd.target_activity AND 
--                     CASE 
--                     WHEN cd.target_object_type IS NULL THEN rcs.reference_object = o.ocel_id
--                     WHEN cd.target_object_type IS NOT NULL THEN  (o.object_type = cd.target_object_type AND EXISTS (SELECT 1
--                                     FROM object_object oo
--                                     WHERE (oo.source_object_id = rcs.reference_object AND oo.target_object_id = o.ocel_id)
--                                             OR (oo.source_object_id = o.ocel_id AND oo.target_object_id = rcs.reference_object)))
--                     END 
--                     -- need to check timestamp as well?
--         LOOP
--             -- Use rel.column_name for each row
--             CASE rel.constraint_variant
--                 WHEN 1 THEN -- response
--                     DELETE FROM response_constraint_status
--                     WHERE id = rel.id; -- Permanently satisfied, remove
--     
--                     -- UPDATE response_constraint_status
--                     -- SET state = 3, target_event_count += 1 -- Permanently satisfied
--                     -- WHERE id = rel.id;
--                 WHEN 2 THEN -- unary response
--                     CASE rel.target_event_count
--                         WHEN 0 THEN
--                             UPDATE response_constraint_status
--                             SET state = 1, target_event_count = target_event_count + 1 -- Temporarily satisfied
--                             WHERE id = rel.id;
--                         ELSE
--                             INSERT INTO experiments.violation_log(message)
--                                     VALUES(FORMAT('Permanent violation of unary response constraint for id %s', rel.id));
--                             DELETE FROM response_constraint_status
--                             WHERE id = rel.id; -- Permanently violated, remove
--     
--                             -- UPDATE response_constraint_status
--                             -- SET state = 4, target_event_count += 1 -- Permanently violated
--                             -- WHERE id = rel.id;
--                     END CASE;
--                 WHEN 3 THEN -- non response
--                     INSERT INTO experiments.violation_log(message)
--                                     VALUES(FORMAT('Permanent violation of non response constraint for id %s', rel.id));
--                     DELETE FROM response_constraint_status
--                     WHERE id = rel.id; -- Permanently violated, remove
--                     -- UPDATE response_constraint_status
--                     -- SET state = 4, target_event_count += 1 -- Permanently violated
--                     -- WHERE id = rel.id;
--             END CASE;
    
--        END LOOP;
        RETURN NEW;
    END;
    $$ LANGUAGE plpgsql;
    """
    logging.log(logging.DEBUG, query)
    cursor.execute(query)

def __define_response_constraint_definition(cur, reference_activity, reference_object_type, target_activity, target_object_type, constraint_variant):
    cur.execute("""
        SELECT cm_ocel_1gb.insert_response_constraint_definition(%s, %s, %s, %s, %s);
    """, (target_activity, reference_activity, target_object_type, reference_object_type, constraint_variant))
    result = cur.fetchone()

    if result is not None:
        return result[0]
    else:
        raise ValueError(f"Constraint definition insertion failed for activities: {reference_activity}, {target_activity}")

def __get_response_activation_query(ref_event_table_name, reference_object_type, constraint_id, trg_name, default_state):
    # currently assuming 1:1 relation between event and object
    # if 0..1 we would need to check whether reference event has empty object
    # if 1..* we would need to insert multiple rows in response_constraint_status table
    query = f"""
        CREATE CONSTRAINT TRIGGER {trg_name}
        AFTER INSERT ON cm_ocel_1gb.{ref_event_table_name}
        DEFERRABLE INITIALLY DEFERRED
        FOR EACH ROW
        EXECUTE FUNCTION cm_ocel_1gb.insert_response_constraint_status_for_ref_event('{reference_object_type}', {constraint_id}, {default_state});
    """

    return query

## todo: different options to define target query
## - either just checking for constraints that involve these activities and object types (for every inserted event?) -> increase counter for those rows,
##      then define a trigger for each change of the counter to check if state needs to be updated/violation is detected
## - or define trigger specific to every constraint
## - or something in between: only for potential target events, check for related events recorded in response_constraint_status table
##      update counters there, and immediately check for violations based on specification of constraint stored in constraint_definition table

#def __get_response_target_query(target_event_table_name, object_types, condition):
#    if len(object_types) == 1:
#        query = __get_response_target_query(target_event_table_name, object_types[0], condition)
#    elif len(object_types) == 2:
#        query = __get_response_target_query(target_event_table_name, object_types[0], object_types[1], condition)
#    else:
#        raise ValueError("Only one or two object types are supported for response constraints.")
#
#    return query

def __get_response_target_trigger(trg_name, ref_event_table_name):
    query = f"""
        CREATE CONSTRAINT TRIGGER {trg_name}
        AFTER INSERT ON cm_ocel_1gb.{ref_event_table_name}
        DEFERRABLE INITIALLY DEFERRED
        FOR EACH ROW
        EXECUTE FUNCTION cm_ocel_1gb.event_insert_trigger_fn();
    """

    return query

def __get_event_table_name(cur, activity):
    cur.execute("SELECT ocel_type FROM cm_ocel_1gb.event_map_type WHERE ocel_type_map = %s;", (activity,))
    result = cur.fetchone()

    if result:
        return result[0]
    else:
        raise ValueError(f"No event table found for activity: {activity}")

def __get_object_type_table_name(cur, object_type):
    cur.execute("SELECT ocel_type FROM cm_ocel_1gb.object_map_type WHERE ocel_type_map = %s;", (object_type,))
    result = cur.fetchone()

    if result:
        return result[0]
    else:
        raise ValueError(f"No ocel type found for object type: {object_type}")


