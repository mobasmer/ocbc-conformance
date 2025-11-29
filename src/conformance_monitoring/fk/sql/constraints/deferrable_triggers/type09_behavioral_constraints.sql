SET search_path TO cm_fk_1gb;

--Response Constraints --
CREATE TABLE IF NOT EXISTS cm_fk_1gb.constraint_state (
    id INTEGER PRIMARY KEY,
    state_name VARCHAR NOT NULL
);

INSERT INTO cm_fk_1gb.constraint_state (id, state_name) VALUES
    (1, 'Temporarily satisfied'),
    (2, 'Temporarily violated'),
    (3, 'Permanently satisfied'),
    (4, 'Permanently violated')
ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS cm_fk_1gb.constraint_variant (
    id INTEGER PRIMARY KEY,
    variant_name VARCHAR NOT NULL
);

INSERT INTO constraint_variant (id, variant_name) VALUES
    (1, 'Response'),
    (2, 'Unary Response'),
    (3, 'Non Response'),
    (4, 'Precedence'),
    (5, 'Unary Precedence'),
    (6, 'Non Precedence'),
    (7, 'Cooccurrence'),
    (8, 'Non Cooccurrence')
ON CONFLICT DO NOTHING;

DROP TABLE IF EXISTS cm_fk_1gb.response_constraint_definition CASCADE;
CREATE TABLE cm_fk_1gb.response_constraint_definition (
    id SERIAL PRIMARY KEY,
    reference_activity VARCHAR NOT NULL,
    target_activity VARCHAR NOT NULL,
    reference_object_type VARCHAR,
    target_object_type VARCHAR,
    constraint_variant INTEGER NOT NULL REFERENCES constraint_variant(id)
);

DROP TABLE IF EXISTS cm_fk_1gb.response_constraint_status;
CREATE TABLE cm_fk_1gb.response_constraint_status (
    id SERIAL PRIMARY KEY,
    reference_event UUID,
    reference_o_orderkey INTEGER REFERENCES cm_fk_1gb.orders(o_orderkey),
    reference_li_orderkey INTEGER,
    reference_li_linenumber INTEGER,
    reference_d_deliverykey INTEGER REFERENCES cm_fk_1gb.delivery(d_deliverykey),
    response_constraint INTEGER NOT NULL REFERENCES response_constraint_definition(id),
    target_event_count INTEGER DEFAULT 0, -- counter of target events appeared so far
    state INTEGER NOT NULL REFERENCES constraint_state(id),
    FOREIGN KEY (reference_li_orderkey, reference_li_linenumber) REFERENCES cm_fk_1gb.lineitem(l_orderkey, l_linenumber)
);

DROP INDEX IF EXISTS rcs_index;
DROP INDEX IF EXISTS rcs_index_order;
DROP INDEX IF EXISTS rcs_index_lineitem;
DROP INDEX IF EXISTS rcs_index_delivery;
CREATE INDEX rcs_index ON cm_fk_1gb.response_constraint_status(reference_event);
CREATE INDEX rcs_index_order ON cm_fk_1gb.response_constraint_status(reference_o_orderkey);
CREATE INDEX rcs_index_lineitem ON cm_fk_1gb.response_constraint_status(reference_li_orderkey, reference_li_orderkey);
CREATE INDEX rcs_index_delivery ON cm_fk_1gb.response_constraint_status(reference_d_deliverykey);


CREATE OR REPLACE FUNCTION cm_fk_1gb.insert_response_constraint_definition(
    p_reference_activity VARCHAR,
    p_target_activity VARCHAR,
    p_reference_object_type VARCHAR,
    p_target_object_type VARCHAR,
    p_constraint_variant INTEGER
) RETURNS INTEGER AS $$
DECLARE
    new_id INTEGER;
BEGIN
    INSERT INTO response_constraint_definition (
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


-- Define triggers for activating response constraints on reference event insertion
 CREATE OR REPLACE FUNCTION cm_fk_1gb.insert_response_constraint_status_for_co_event() RETURNS trigger AS $$
            DECLARE
                p_response_constraint_id INTEGER;
            BEGIN
                SELECT TG_ARGV[0]::INTEGER INTO p_response_constraint_id;

                INSERT INTO response_constraint_status (
                    reference_event,
                    reference_o_orderkey,
                    response_constraint,
                    target_event_count,
                    state
                ) VALUES (
                    NEW.event_id,
                    NEW.eco_orderkey,
                    p_response_constraint_id,
                    0,
                    2 -- Temporarily violated
                );
            RETURN NEW;
            END;
            $$ LANGUAGE plpgsql;


 CREATE OR REPLACE FUNCTION cm_fk_1gb.insert_response_constraint_status_for_pi_event() RETURNS trigger AS $$
            DECLARE
                p_response_constraint_id INTEGER;
            BEGIN
                SELECT TG_ARGV[0]::INTEGER INTO p_response_constraint_id;

                INSERT INTO response_constraint_status (
                    reference_event,
                    reference_li_orderkey,
                    reference_li_linenumber,
                    response_constraint,
                    target_event_count,
                    state
                ) VALUES (
                    NEW.event_id,
                    NEW.epi_orderkey,
                    NEW.epi_linenumber,
                    p_response_constraint_id,
                    0,
                    2
                );
            RETURN NEW;
            END;
            $$ LANGUAGE plpgsql;

 CREATE OR REPLACE FUNCTION cm_fk_1gb.insert_response_constraint_status_for_wi_event() RETURNS trigger AS $$
            DECLARE
                p_response_constraint_id INTEGER;
            BEGIN
                SELECT TG_ARGV[0]::INTEGER INTO p_response_constraint_id;

                INSERT INTO response_constraint_status (
                    reference_event,
                    reference_li_orderkey,
                    reference_li_linenumber,
                    response_constraint,
                    target_event_count,
                    state
                ) VALUES (
                    NEW.event_id,
                    NEW.ewi_orderkey,
                    NEW.ewi_linenumber,
                    p_response_constraint_id,
                    0,
                    2
                );
            RETURN NEW;
            END;
            $$ LANGUAGE plpgsql;

DO $$
    DECLARE
        co_pi_constraint_id INTEGER;
        pi_wi_constraint_id INTEGER;
        wi_di_constraint_id INTEGER;
    BEGIN
    -- Define response constraints
    SELECT cm_fk_1gb.insert_response_constraint_definition(
        'Create Order',
        'Pick Item',
        'Order',
        'Line Item',
        1 -- Response
    ) INTO co_pi_constraint_id;

    SELECT cm_fk_1gb.insert_response_constraint_definition(
        'Pick Item',
        'Wrap Item',
        'Line Item',
        Null,
        2 -- Unary Response
    ) INTO pi_wi_constraint_id;

    SELECT cm_fk_1gb.insert_response_constraint_definition(
        'Wrap Item',
        'Deliver Items',
        'Line Item',
        'Delivery',
        2 -- Unary Response
    ) INTO wi_di_constraint_id;

    EXECUTE FORMAT('CREATE CONSTRAINT TRIGGER trg_response_activation_createorder_pickitem
    AFTER INSERT ON ocbc.cm_fk_1gb.event_createorder
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW
    EXECUTE FUNCTION cm_fk_1gb.insert_response_constraint_status_for_co_event(%s);', co_pi_constraint_id);

    EXECUTE FORMAT('CREATE CONSTRAINT TRIGGER trg_response_activation_pickitem_wrapitem
    AFTER INSERT ON cm_fk_1gb.event_pickitem
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW
    EXECUTE FUNCTION cm_fk_1gb.insert_response_constraint_status_for_pi_event(%s);', pi_wi_constraint_id);

    EXECUTE FORMAT('CREATE CONSTRAINT TRIGGER trg_response_activation_wrapitem_deliveritems
    AFTER INSERT ON ocbc.cm_fk_1gb.event_wrapitem
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW
    EXECUTE FUNCTION cm_fk_1gb.insert_response_constraint_status_for_wi_event(%s);', wi_di_constraint_id);
END $$;

-- Define triggers for updating response constraint status on target event insertion
CREATE OR REPLACE FUNCTION update_response_constraint_status(constraint_variant int, te_count int, e_constr_id int)
    RETURNS VOID AS $$
    BEGIN
    -- Use rel.column_name for each row
        CASE constraint_variant
            WHEN 1 THEN -- response
                DELETE FROM response_constraint_status
                WHERE id = e_constr_id; -- Permanently satisfied, remove

                -- UPDATE response_constraint_status
                -- SET state = 3, target_event_count += 1 -- Permanently satisfied
                -- WHERE id = rel.id;
            WHEN 2 THEN -- unary response
                CASE te_count -- previous target event count
                    WHEN 0 THEN
                        UPDATE response_constraint_status
                        SET state = 1, target_event_count = target_event_count + 1 -- Temporarily satisfied
                        WHERE id = e_constr_id;

                    ELSE
                        INSERT INTO experiments.violation_log(message)
                        VALUES(FORMAT('Permanent violation of unary response constraint for id %s', e_constr_id));

                        DELETE FROM response_constraint_status
                        WHERE id = e_constr_id; -- Permanently violated, remove

                        -- UPDATE response_constraint_status
                        -- SET state = 4, target_event_count += 1 -- Permanently violated
                        -- WHERE id = rel.id;
                END CASE;
            WHEN 3 THEN -- non response
                INSERT INTO experiments.violation_log(message)
                        VALUES(FORMAT('Permanent violation of non response constraint for id %s', e_constr_id));

                DELETE FROM response_constraint_status
                    WHERE id = e_constr_id; -- Permanently violated, remove
                    -- UPDATE response_constraint_status
                    -- SET state = 4, target_event_count += 1 -- Permanently violated
                    -- WHERE id = rel.id;
        END CASE;
        RETURN;
    END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION insert_target_event_for_co_response_pi()
    RETURNS TRIGGER AS $$
    BEGIN
            PERFORM cm_fk_1gb.update_response_constraint_status(cd.constraint_variant, rcs.target_event_count, rcs.id)
            FROM  cm_fk_1gb.lineitem li
                JOIN cm_fk_1gb.response_constraint_status rcs ON rcs.reference_o_orderkey = li.l_orderkey
                JOIN cm_fk_1gb.response_constraint_definition cd ON cd.id = rcs.response_constraint
            WHERE li.l_orderkey = NEW.epi_orderkey AND li.l_linenumber = NEW.epi_linenumber AND cd.reference_activity = 'Create Order';
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER trg_response_target_event_insertion_createorder_pickitem
AFTER INSERT ON cm_fk_1gb.event_pickitem
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION insert_target_event_for_co_response_pi();

CREATE OR REPLACE FUNCTION insert_target_event_for_pi_response_wi()
    RETURNS TRIGGER AS $$
    BEGIN
        PERFORM cm_fk_1gb.update_response_constraint_status(cd.constraint_variant, rcs.target_event_count, rcs.id)
        FROM cm_fk_1gb.lineitem li
            JOIN cm_fk_1gb.response_constraint_status rcs ON rcs.reference_li_orderkey = li.l_orderkey AND rcs.reference_li_linenumber = li.l_linenumber
            JOIN cm_fk_1gb.response_constraint_definition cd ON cd.id = rcs.response_constraint
        WHERE NEW.ewi_orderkey = li.l_orderkey AND NEW.ewi_linenumber = li.l_linenumber AND cd.reference_activity = 'Pick Item';
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER trg_response_target_event_insertion_pickitem_wrapitem
AFTER INSERT ON cm_fk_1gb.event_wrapitem
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION insert_target_event_for_pi_response_wi();

CREATE OR REPLACE FUNCTION insert_target_event_for_wi_response_di()
    RETURNS TRIGGER AS $$
    BEGIN
        PERFORM cm_fk_1gb.update_response_constraint_status( cd.constraint_variant, rcs.target_event_count, rcs.id)
        FROM  cm_fk_1gb.lineitem li -- lineitem is the target object type, if we know from def that each deliver items refers to one  cm_fk_1gb.delivery and there is 1:n relation
                            -- between  cm_fk_1gb.delivery and lineitem we can use  cm_fk_1gb.delivery key directly and skip some joins?
            JOIN cm_fk_1gb.response_constraint_status rcs ON rcs.reference_li_orderkey = li.l_orderkey AND rcs.reference_li_linenumber = li.l_linenumber
            JOIN cm_fk_1gb.response_constraint_definition cd ON cd.id = rcs.response_constraint
        WHERE NEW.eDI_deliverykey = li.d_deliverykey AND cd.reference_activity = 'Wrap Item'; -- also skip join by using target activity?

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER trg_response_target_event_insertion_wrapitem_deliveritems
AFTER INSERT ON cm_fk_1gb.event_deliveritems
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION insert_target_event_for_wi_response_di();


-- Unary Precedence: Pick Item  -->o Wrap item --
CREATE OR REPLACE FUNCTION cm_fk_1gb.trg_function_pickitem_before_wrapitem()
RETURNS TRIGGER AS $$
DECLARE
    count_prev_events INTEGER;
BEGIN
    SELECT COUNT(*) INTO count_prev_events
    FROM cm_fk_1gb.event_pickitem epi
    WHERE epi.epi_linenumber = NEW.ewi_linenumber AND epi.epi_orderkey = NEW.ewi_orderkey
      AND epi.event_time < NEW.event_time;

    IF 1 <> count_prev_events THEN
        INSERT INTO experiments.violation_log(message)
                        VALUES(FORMAT('Unary precedence violation: Pick item -->o Wrap item, Pick item event %s at time %s has no or more than one preceding Pick item events (count: %s)',  NEW.event_id, NEW.event_time, count_prev_events));
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER constraint_pickitem_before_wrapitem
AFTER INSERT ON cm_fk_1gb.event_wrapitem
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION cm_fk_1gb.trg_function_pickitem_before_wrapitem();


-- Unary Precedence: Create Order -->o Pick Item --
CREATE OR REPLACE FUNCTION cm_fk_1gb.trg_function_createorder_before_pickitem()
RETURNS TRIGGER AS $$
DECLARE
    count_prev_events INTEGER;
BEGIN
    SELECT COUNT(*) INTO count_prev_events
    FROM  cm_fk_1gb.lineitem li -- lineitem is the reference object type
        JOIN  cm_fk_1gb.orders o ON o.o_orderkey = li.l_orderkey -- order is the target object type
        JOIN cm_fk_1gb.event_createorder eco ON eco.eco_orderkey = o.o_orderkey
    WHERE li.l_linenumber = NEW.epi_linenumber AND li.l_orderkey = NEW.epi_orderkey
      AND eco.event_time < NEW.event_time;

    IF 1 <> count_prev_events THEN
        INSERT INTO experiments.violation_log(message)
                        VALUES(FORMAT('Unary precedence violation: Create order -->o Pick item, Pick item event %s at time %s has no or more than one preceding Create order events (count: %s)',  NEW.event_id, NEW.event_time, count_prev_events));
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER constraint_createorder_before_pickitem
AFTER INSERT ON cm_fk_1gb.event_pickitem
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION cm_fk_1gb.trg_function_createorder_before_pickitem();

-- Precedence: Wrap items -->o Deliver items --
CREATE OR REPLACE FUNCTION cm_fk_1gb.trg_function_wrap_before_deliver()
RETURNS TRIGGER AS $$
DECLARE
    count_prev_events INTEGER;
BEGIN
    SELECT COUNT(*) INTO count_prev_events
    FROM  cm_fk_1gb.delivery d --  cm_fk_1gb.lineitem is the target object type
        JOIN  cm_fk_1gb.lineitem li ON li.d_deliverykey = d.d_deliverykey
        JOIN cm_fk_1gb.event_wrapitem ewi ON ewi.ewi_linenumber = li.l_linenumber AND ewi.ewi_orderkey = li.l_orderkey
    WHERE d.d_deliverykey = NEW.edi_deliverykey
      AND ewi.event_time < NEW.event_time;

    IF 0 = count_prev_events THEN
        INSERT INTO experiments.violation_log(message)
                            VALUES(FORMAT('Precedence violation: Wrap item -->>o Deliver items, Deliver items event %s at time %s has no preceding Pick item events (count: %s)',  NEW.event_id, NEW.event_time, count_prev_events));
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;


CREATE CONSTRAINT TRIGGER constraint_wrapitem_before_deliveritems
AFTER INSERT ON cm_fk_1gb.event_deliveritems
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION cm_fk_1gb.trg_function_wrap_before_deliver();



-- (Unary) Precedence Constraints - Basic structure --
/*
CREATE OR REPLACE FUNCTION trg_predence()
RETURNS TRIGGER AS $$
DECLARE
    count_prev_events INTEGER;
BEGIN
    SELECT COUNT(*) INTO count_prev_events
    -- u shape: table repr. reference object type join table repres. target object type join event table repres. target event type
    -- v shape: table repr. intermediary object type join table repres. target event type
    FROM lineitem li -- lineitem is the target object type
        JOIN cm_fk_1gb.event_pickitem epi ON epi.ePI_orderkey = li.l_orderkey AND epi.ePI_linenumber = li.l_linenumber
    WHERE li.l_linenumber = NEW.li_linenumber AND li.l_orderkey = NEW.order_id
      AND epi.event_time < NEW.event_time;
    -- everything related to newly inserted reference event

    -- Depending on the constraint type, modify the condition below: "1 <> count_prev_events" unary, "0 = count_prev_events" precedence, "0 <> count_prev_events" non precedence violation.
    IF 1 <> count_prev_events THEN
        RAISE NOTICE 'Unary precedence violation: Pick item -->o Wrap item, Pick item event % at time % has no or more than one preceding Pick item events (count: %)', NEW.event_id, NEW.event_time, count_prev_events;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER constraint_pickitem_before_wrapitem
AFTER INSERT ON cm_fk_1gb.event_wrapitem
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION trg_function_pickitem_before_wrapitem();
*/

-- Coexistence/Non-Coexistence Constraints --
/*
Would be realized through two triggers, Precedence and Response,
one for each direction of the constraint.
Coexistence
If precedence reports non-violation -> permantenly satisfied as occurred at least once.
If precedence reports violation -> temporarily violated, activate response.

Non-Coexistence
If precedence reports non-violation -> permantenly violated as occurred at least once.
If precedence reports violation -> temporarily satisfaction, activate response.
*/

-- Response Constraints - Basic structure --

/*
     Create intermediary tables to store constraint definitions and their current status (per reference event and object).
     Insert constraint definitions into the definition table.
     Create triggers on the reference event tables to insert new entries into the status table upon insertion of reference events.
     Create triggers on the target event tables to update the status table upon insertion of target events.
 */