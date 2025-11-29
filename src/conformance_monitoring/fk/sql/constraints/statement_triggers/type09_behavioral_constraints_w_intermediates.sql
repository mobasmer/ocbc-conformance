-- TODO: need to consider non-existence of events - like create order without pick item
    -- need some kind of interval or point in time where this is supposed to be checked (w/o intermediate results)
    -- or keep intermediate table which records whether constraint is perm/temp viol/satisfied
    -- for each create order event
-- Response constraint: create order o->> pick item
-- Unary precedence constraint: pick item ->o wrap item
-- activated by create order, count all pick item events that happened after create order event

-- non-precedence: easy to check, just check that there is no such event before at insertion of source event (IF EXISTS instead of NOT EXISTS/ COUNT)
-- non-response: as there is no triggering target event afterwards, need some kind of interval or point in time where this is supposed to be checked (w/o intermediate results)
    -- or we could check at any insertion of the target event whether there is no corresponding source event before
-- non-coexistence: need to check that there is no such event before or after, so need to store the last event time in a table somewhere (bidirectional check, twice non-response?)

-- TODO: upon insertion on reference event table, update constraint status table (insert new rows)
    -- upon insertion on target event table, update constraint status table (join with reference events to update counts and status), then check for violations and raise notices

CREATE OR REPLACE FUNCTION trg_check_behavioral_constraints(constraint_type VARCHAR,
                                                            ref_object_type VARCHAR, target_object_type VARCHAR DEFAULT NULL,
                                                            ref_event_table_name VARCHAR, target_event_table_name VARCHAR)
                                                          --triggered_on_ref BOOLEAN)
    RETURNS void AS $$
    DECLARE
        violation RECORD;
        query TEXT;

    BEGIN
        --ref_event_table_name := CASE
        --    WHEN triggered_on_ref THEN 'new_events'
        --    ELSE ref_event_table_name END;

        --target_event_table_name := CASE
        --    WHEN !triggered_on_ref THEN 'new_events'
        --    ELSE ref_event_table_name END;

        IF target_object_type IS NULL THEN
             query := format(
            ''' SELECT ref.ocel_event_id, COUNT(*) AS target_event_count
                FROM %I ref
                    JOIN event_object eo1 ON eo1.ocel_event_id = ref.ocel_id
                    JOIN object o ON eo1.ocel_object_id = o.ocel_id
                    JOIN object_map_type omt ON o.object_type = omt.ocel_type
                    JOIN event_object eo2 ON eo1.ocel_object_id = eo2.ocel_object_id
                    JOIN %I tar ON eo2.ocel_event_id = tar.ocel_id
           WHERE omt.ocel_type_map = $1 AND
                    CASE
                        WHEN $2 LIKE ''%Precedence'' THEN ref.ocel_time > tar.ocel_time
                        WHEN $2 LIKE ''%Response'' THEN ref.ocel_time < tar.ocel_time
                        ELSE True END
           GROUP BY eo1.ocel_event_id
           HAVING CASE
                    WHEN $2 LIKE ''Unary %'' THEN COUNT(*) <> 1
                    WHEN $2 = ''Non %'' THEN COUNT(*) > 0
                    ELSE COUNT(*) = 0 END;''',
            ref_event_table_name,
            target_event_table_name);

             FOR violation IN EXECUTE query USING ref_object_type, constraint_type
                LOOP
                    IF constraint_type LIKE '%Precedence' THEN
                        IF (constraint_type = 'Precedence' OR constraint_type = 'Unary Precedence') AND violation.target_event_count = 0 THEN
                            RAISE NOTICE 'Permanent Violation % -->>o %: Event ID % has 0 target events linked occurring before it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id;
                        ELSIF (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                            RAISE NOTICE 'Permanent Violation of % -->o %: Event ID % has % target events linked occurring before it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                        ELSIF constraint_type = 'Non Response' AND violation.target_event_count > 0 THEN
                            RAISE NOTICE 'Permanent Violation of % -x->o %: Event ID % has % target events linked occurring before it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                        END IF;
                    ELSIF constraint_type LIKE '%Response' THEN
                        IF (constraint_type = 'Response' OR constraint_type = 'Unary Response') AND violation.target_event_count = 0 THEN
                            RAISE NOTICE 'Temporary Violation % o-->> %: Event ID % has 0 target events linked occurring after it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id;
                        ELSIF (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                            RAISE NOTICE 'Permanent Violation of % o--> %: Event ID % has % target events linked occurring after it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                        ELSIF constraint_type = 'Non Response' AND violation.target_event_count > 0 THEN
                            RAISE NOTICE 'Permanent Violation of % o-x-> %: Event ID % has % target events linked occurring after it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                        END IF;
                    ELSIF constraint_type LIKE 'Cooccurrence' THEN
                        IF constraint_type = 'Cooccurrence' AND violation.target_event_count < 1 THEN
                            RAISE NOTICE 'Temporary Violation of Cooccurrence % o--o %: Event ID % has % target events linked.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                        ELSIF constraint_type = 'Non Cooccurrence' AND violation.target_event_count <> 0 THEN
                            RAISE NOTICE 'Permanent Violation of Non Cooccurrence % o-x-o %: Event ID % has % target events linked.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                        END IF;
                    END IF;
                    RAISE NOTICE '';
                END LOOP;




      ELSE
         query := format(
            ''' SELECT ref.ocel_event_id, COUNT(*) AS target_event_count
            FROM %I ref
                JOIN event_object eo1 ON eo2.ocel_event_id = ref.ocel_id
                JOIN object o1 ON eo1.ocel_object_id = o1.ocel_id
                JOIN object_map_type omt1 ON o1.object_type = omt1.ocel_type
                JOIN object_object oo ON eo1.ocel_object_id = oo.target_object_id OR eo1.ocel_object_id = oo.source_object_id
                JOIN event_object eo2 ON oo.source_object_id = eo2.ocel_object_id OR oo.target_object_id = eo2.ocel_object_id
                JOIN object o2 ON eo2.ocel_object_id = o2.ocel_id
                JOIN object_map_type omt2 ON o2.object_type = omt2.ocel_type
                JOIN %I tar ON eo2.ocel_event_id = tar.ocel_id
           WHERE omt1.ocel_type_map = $1 AND omt2.ocel_type_map = $2 AND
                    CASE
                        WHEN $3 LIKE ''%Precedence'' THEN ref.ocel_time > tar.ocel_time
                        WHEN $3 LIKE ''%Response'' THEN ref.ocel_time < tar.ocel_time
                        ELSE True END
           GROUP BY eo1.ocel_event_id
           HAVING CASE
                    WHEN $3 LIKE ''Unary %'' THEN COUNT(*) <> 1
                    WHEN $3 = ''Non %'' THEN COUNT(*) > 0
                    ELSE COUNT(*) = 0 END
            ;''',
            -- TODO: CHECK!1!1 whether for event_id only or in conjunction with objects
            ref_event_table_name
            target_event_table_name);

            FOR violation IN EXECUTE query USING ref_object_type, target_object_type, constraint_type
            LOOP
                IF constraint_type LIKE '%Precedence' THEN
                    IF (constraint_type = 'Precedence' OR constraint_type = 'Unary Precedence') AND violation.target_event_count = 0 THEN
                        RAISE NOTICE 'Permanent Violation % -->>o %: Event ID % has 0 target events linked occurring before it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id;
                    ELSIF (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                        RAISE NOTICE 'Permanent Violation of % -->o %: Event ID % has % target events linked occurring before it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                    ELSIF constraint_type = 'Non Response' AND violation.target_event_count > 0 THEN
                        RAISE NOTICE 'Permanent Violation of % -x->o %: Event ID % has % target events linked occurring before it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                    END IF;
                ELSIF constraint_type LIKE '%Response' THEN
                    IF (constraint_type = 'Response' OR constraint_type = 'Unary Response') AND violation.target_event_count = 0 THEN
                        RAISE NOTICE 'Temporary Violation % o-->> %: Event ID % has 0 target events linked occurring after it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id;
                    ELSIF (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                        RAISE NOTICE 'Permanent Violation of % o--> %: Event ID % has % target events linked occurring after it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                    ELSIF constraint_type = 'Non Response' AND violation.target_event_count > 0 THEN
                        RAISE NOTICE 'Permanent Violation of % o-x-> %: Event ID % has % target events linked occurring after it.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                    END IF;
                ELSIF constraint_type LIKE 'Cooccurrence' THEN
                    IF constraint_type = 'Cooccurrence' AND violation.target_event_count < 1 THEN
                        RAISE NOTICE 'Temporary Violation of Cooccurrence % o--o %: Event ID % has % target events linked.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                    ELSIF constraint_type = 'Non Cooccurrence' AND violation.target_event_count <> 0 THEN
                        RAISE NOTICE 'Permanent Violation of Non Cooccurrence % o-x-o %: Event ID % has % target events linked.', ref_event_table_name, target_event_table_name, violation.ocel_event_id, violation.target_event_count;
                    END IF;
                END IF;
                RAISE NOTICE '';
            END LOOP;
        END IF;


    END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION insert_response_constraint_definition(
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

-- Trigger function called upon insertion of new reference events to insert corresponding rows in response_constraint_status table
CREATE OR REPLACE FUNCTION insert_response_constraint_status_for_ref_event() RETURNS trigger AS $$
            BEGIN
                -- TODO: is constraint activated for occurrence of event with ref activity + object of ref object type or upon occurrence of event sufficient?
                WITH ins_status_for_ref_events AS (
                    INSERT INTO cm_ocel_1gb.response_constraint_status (
                        reference_event,
                        reference_object,
                        constraint_def,
                        target_event_count,
                        state
                    )
                    SELECT nre.ocel_id AS reference_event,
                           o.ocel_id AS reference_object,
                           rcd.id AS constraint_def,
                           0 AS target_event_count,
                           CASE
                               WHEN cv.variant_name LIKE 'Non%' THEN 1
                               ELSE 2
                           END AS state
                    FROM new_ref_events nre
                        JOIN event_object eo ON nre.ocel_id = eo.ocel_event_id
                        JOIN object o ON eo.ocel_object_id = o.ocel_id
                        JOIN cm_ocel_1gb.response_constraint_definition rcd ON nre.ocel_type = rcd.reference_activity AND o.object_type = rcd.reference_object_type
                        JOIN cm_ocel_1gb.constraint_variant cv ON rcd.constraint_variant = cv.id
                    RETURNING *
                )

                    UPDATE cm_ocel_1gb.response_constraint_status AS rcs
                    SET rcs.target_event_count = rcs.target_event_count + s.count
                    FROM
                        (SELECT ) AS s
                    WHERE t.id = s.product_id;

            RETURN NEW;
            END;
            $$ LANGUAGE plpgsql;



-- TODO: need to consider which event activates trigger
    -- Decided for target event triggering check of constraints because only these can change the satisfaction/violation status of the constraint
    -- However, we assume that events are inserte on a regular basis, so that temporary violations can be detected eventually
    -- Because, if we do not insert target events, violations of newly inserted source events cannot be detected
    -- TODO: check triggering on both sides?

-- Unary Precedence constraint: create order ->o pick item
CREATE OR REPLACE FUNCTION trg_func_for_event_createorder()
RETURNS trigger AS $$
BEGIN
    PERFORM trg_check_behavioral_constraints('Unary Precedence',
                                                  'Line Item', 'Orders', 'event_pickitem', 'event_createorder');
    -- Add more as needed
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_createorder_constraint_checking ON event_createorder;
CREATE TRIGGER trg_createorder_constraint_checking
AFTER INSERT ON event_createorder
FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_createorder();

-- Unary precedence constraint: pick item ->o wrap item
-- +
-- Response constraint: create order o->> pick item
CREATE OR REPLACE FUNCTION trg_func_for_event_pickitem()
RETURNS trigger AS $$
BEGIN
    PERFORM trg_check_behavioral_constraints('Response',
                                                  'Orders', 'Line Item', 'event_createorder', 'event_pickitem');
    PERFORM trg_check_behavioral_constraints('Unary Precedence',
                                                  'Line Item', NULL, 'event_wrap_item', 'event_pickitem');
    -- Add more as needed
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pickitem_constraint_checking ON event_pickitem;
CREATE TRIGGER trg_pickitem_constraint_checking
AFTER INSERT ON event_pickitem
FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_pickitem();

-- Unary response constraint: pick item o-> wrap item
-- +
-- Precedence constraint: wrap item ->>o deliver items
CREATE OR REPLACE FUNCTION trg_func_for_event_wrapitem()
RETURNS trigger AS $$
BEGIN
    PERFORM trg_check_behavioral_constraints('Unary Response',
                                                  'Line Item', NULL, 'event_pickitem', 'event_wrapitem');
    PERFORM trg_check_behavioral_constraints('Precedence',
                                                  'Delivery', 'Line Item', 'event_deliveritems', 'event_wrapitem');
    -- Add more as needed
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_wrapitem_constraint_checking ON event_wrapitem;
CREATE TRIGGER trg_wrapitem_constraint_checking
AFTER INSERT ON event_wrapitem
FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_wrapitem();


-- Unary response constraint: wrap item o-> deliver items
CREATE OR REPLACE FUNCTION trg_func_for_event_deliveritems()
RETURNS trigger AS $$
BEGIN
    PERFORM trg_check_behavioral_constraints('Unary Response',
                                                  'Line Item', 'Delivery', 'event_wrapitem', 'event_deliveritems');
    -- Add more as needed
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_deliveritems_constraint_checking ON event_deliveritems;
CREATE TRIGGER trg_deliveritems_constraint_checking
AFTER INSERT ON event_deliveritems
FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_deliveritems();




