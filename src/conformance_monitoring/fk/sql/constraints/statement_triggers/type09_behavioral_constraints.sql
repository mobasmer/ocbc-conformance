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

-- TODO: need to consider which event activates trigger
-- Decided for target event triggering check of constraints because only these can change the satisfaction/violation status of the constraint
-- However, we assume that events are inserte on a regular basis, so that temporary violations can be detected eventually
-- Because, if we do not insert target events, violations of newly inserted source events cannot be detected
-- TODO: check triggering on both sides?

-- Unary Precedence constraint: create order ->o pick item
CREATE OR REPLACE FUNCTION trg_func_for_event_createorder()
    RETURNS trigger AS
$$
BEGIN
    WITH pick_item_unary_precedence_create_order AS
             (SELECT ref.event_id,
                     COUNT(DISTINCT tar.event_id) AS target_event_count,
                     'Unary Precedence'           AS constraint_type,
                     'event_pickitem'             AS ref_event_table_name,
                     'event_createorder'          AS target_event_table_name
              FROM cm_fk_1gb.event_pickitem ref
                       LEFT JOIN cm_fk_1gb.lineitem li
                                 ON li.l_orderkey = ref.epi_orderkey AND li.l_linenumber = ref.epi_linenumber
                       LEFT JOIN cm_fk_1gb.orders o ON o.o_orderkey = li.l_orderkey
                       LEFT JOIN cm_fk_1gb.event_createorder tar ON tar.eco_orderkey = o.o_orderkey
              WHERE tar.event_id IS NULL
                 OR ref.event_time > tar.event_time
              GROUP BY ref.event_id
              HAVING COUNT(DISTINCT tar.event_id) <> 1)
    INSERT
    INTO experiments.violation_log(message)
    SELECT CASE
               WHEN (constraint_type = 'Precedence' OR constraint_type = 'Unary Precedence') AND
                    violation.target_event_count = 0 THEN
                   FORMAT(
                           'Permanent Violation %s -->>o %s: Event ID %s has 0 target events linked occurring before it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id)
               WHEN (constraint_type = 'Unary Precedence' AND violation.target_event_count > 1) THEN
                   FORMAT(
                           'Permanent Violation of %s -->o %s: Event ID %s has %s target events linked occurring before it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id,
                           violation.target_event_count) END
    FROM pick_item_unary_precedence_create_order violation;

    -- Add more as needed
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_createorder_constraint_checking ON event_createorder;
CREATE TRIGGER trg_createorder_constraint_checking
    AFTER INSERT
    ON event_createorder
    FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_createorder();

-- Unary precedence constraint: pick item ->o wrap item
-- +
-- Response constraint: create order o->> pick item
CREATE OR REPLACE FUNCTION trg_func_for_event_pickitem()
    RETURNS trigger AS
$$
BEGIN
    WITH create_order_response_pick_item AS
             (SELECT ref.event_id,
                     COUNT(DISTINCT tar.event_id) AS target_event_count,
                     'Response'                   AS constraint_type,
                     'event_createorder'          AS ref_event_table_name,
                     'event_pickitem'             AS target_event_table_name
              FROM cm_fk_1gb.event_createorder ref
                       LEFT JOIN cm_fk_1gb.orders o ON o.o_orderkey = ref.eco_orderkey
                       LEFT JOIN cm_fk_1gb.lineitem li ON li.l_orderkey = o.o_orderkey
                       LEFT JOIN cm_fk_1gb.event_pickitem tar
                                 ON li.l_linenumber = tar.epi_linenumber AND li.l_orderkey = tar.epi_orderkey
              WHERE tar.event_id IS NULL
                 OR ref.event_time < tar.event_time
              GROUP BY ref.event_id
              HAVING COUNT(DISTINCT tar.event_id) = 0),
        wrap_item_unary_precedence_pick_item AS
             (SELECT ref.event_id,
                     COUNT(DISTINCT tar.event_id) AS target_event_count,
                     'Unary Precedence'           AS constraint_type,
                     'event_wrapitem'             AS ref_event_table_name,
                     'event_pickitem'             AS target_event_table_name
              FROM cm_fk_1gb.event_wrapitem ref
                       LEFT JOIN cm_fk_1gb.lineitem li
                                 ON li.l_linenumber = ref.ewi_linenumber AND li.l_orderkey = ref.ewi_orderkey
                       LEFT JOIN cm_fk_1gb.event_pickitem tar
                                 ON li.l_linenumber = tar.epi_linenumber AND li.l_orderkey = tar.epi_orderkey
              WHERE tar.event_id IS NULL
                 OR ref.event_time > tar.event_time
              GROUP BY ref.event_id
              HAVING COUNT(DISTINCT tar.event_id) <> 1)
    INSERT
    INTO experiments.violation_log(message)
    SELECT CASE
               WHEN (constraint_type = 'Precedence' OR constraint_type = 'Unary Precedence') AND
                    violation.target_event_count = 0 THEN
                   FORMAT(
                           'Permanent Violation %s -->>o %s: Event ID %s has 0 target events linked occurring before it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id)
               WHEN (constraint_type = 'Unary Precedence' AND violation.target_event_count > 1) THEN
                   FORMAT(
                           'Permanent Violation of %s -->o %s: Event ID %s has %s target events linked occurring before it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id,
                           violation.target_event_count)
               WHEN (constraint_type = 'Response' OR constraint_type = 'Unary Response') AND
                    violation.target_event_count = 0 THEN
                   FORMAT(
                           'Temporary Violation %s o-->> %s: Event ID %s has 0 target events linked occurring after it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id)
               END
        FROM (SELECT * FROM wrap_item_unary_precedence_pick_item UNION ALL SELECT * FROM create_order_response_pick_item) violation;

        RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_pickitem_constraint_checking ON event_pickitem;
CREATE TRIGGER trg_pickitem_constraint_checking
    AFTER INSERT
    ON event_pickitem
    FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_pickitem();

-- Unary response constraint: pick item o-> wrap item
-- +
-- Precedence constraint: wrap item ->>o deliver items
CREATE OR REPLACE FUNCTION trg_func_for_event_wrapitem()
    RETURNS trigger AS
$$
BEGIN
    WITH pick_item_unary_response_wrap_item AS
             (SELECT ref.event_id,
                     COUNT(DISTINCT tar.event_id) AS target_event_count,
                     'Unary Response'             AS constraint_type,
                     'event_pickitem'             AS ref_event_table_name,
                     'event_wrapitem'             AS target_event_table_name
              FROM cm_fk_1gb.event_pickitem ref
                       LEFT JOIN cm_fk_1gb.lineitem li
                                 ON li.l_linenumber = ref.epi_linenumber AND li.l_orderkey = ref.epi_orderkey
                       LEFT JOIN cm_fk_1gb.event_wrapitem tar
                                 ON li.l_linenumber = tar.ewi_linenumber AND li.l_orderkey = tar.ewi_orderkey
              WHERE tar.event_id IS NULL
                 OR ref.event_time < tar.event_time
              GROUP BY ref.event_id
              HAVING COUNT(DISTINCT tar.event_id) <> 1),
        deliver_items_precedence_wrap_item AS
             (SELECT ref.event_id,
                     COUNT(DISTINCT tar.event_id) AS target_event_count,
                     'Precedence'                 AS constraint_type,
                     'event_deliveritems'         AS ref_event_table_name,
                     'event_wrapitem'             AS target_event_table_name
              FROM cm_fk_1gb.event_deliveritems ref
                       LEFT JOIN cm_fk_1gb.delivery d ON ref.edi_deliverykey = d.d_deliverykey
                       LEFT JOIN cm_fk_1gb.lineitem li ON li.d_deliverykey = d.d_deliverykey
                       LEFT JOIN cm_fk_1gb.event_wrapitem tar
                                 ON tar.ewi_orderkey = li.l_orderkey AND tar.ewi_linenumber = li.l_linenumber
              WHERE tar.event_id IS NULL
                 OR ref.event_time < tar.event_time
              GROUP BY ref.event_id
              HAVING COUNT(DISTINCT tar.event_id) <> 1)
    INSERT
    INTO experiments.violation_log(message)
    SELECT CASE
               WHEN (constraint_type = 'Precedence' OR constraint_type = 'Unary Precedence') AND
                    violation.target_event_count = 0 THEN
                   FORMAT(
                           'Permanent Violation %s -->>o %s: Event ID %s has 0 target events linked occurring before it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id)
               WHEN (constraint_type = 'Response' OR constraint_type = 'Unary Response') AND
                    violation.target_event_count = 0 THEN
                   FORMAT(
                           'Temporary Violation %s o-->> %s: Event ID %s has 0 target events linked occurring after it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id)
               WHEN (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                   FORMAT(
                           'Permanent Violation of %s o--> %s: Event ID %s has %s target events linked occurring after it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id,
                           violation.target_event_count) END
    FROM (
          SELECT *
          FROM pick_item_unary_response_wrap_item
          UNION ALL
          SELECT *
          FROM deliver_items_precedence_wrap_item) AS violation;

    -- Add more as needed
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_wrapitem_constraint_checking ON event_wrapitem;
CREATE TRIGGER trg_wrapitem_constraint_checking
    AFTER INSERT
    ON event_wrapitem
    FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_wrapitem();


-- Unary response constraint: wrap item o-> deliver items
CREATE OR REPLACE FUNCTION trg_func_for_event_deliveritems()
    RETURNS trigger AS
$$
BEGIN
    WITH wrap_item_unary_response_deliver_items AS
             (SELECT ref.event_id,
                     COUNT(DISTINCT tar.event_id) AS target_event_count,
                     'Unary Response'             AS constraint_type,
                     'event_wrapitem'             AS ref_event_table_name,
                     'event_deliveritems'         AS target_event_table_name
              FROM cm_fk_1gb.event_wrapitem ref
                       LEFT JOIN cm_fk_1gb.lineitem li
                                 ON li.l_orderkey = ref.ewi_orderkey AND li.l_linenumber = ref.ewi_linenumber
                       LEFT JOIN cm_fk_1gb.delivery d ON li.d_deliverykey = d.d_deliverykey
                       LEFT JOIN cm_fk_1gb.event_deliveritems tar ON tar.edi_deliverykey = d.d_deliverykey
              WHERE tar.event_id IS NULL
                 OR ref.event_time < tar.event_time
              GROUP BY ref.event_id
              HAVING COUNT(DISTINCT tar.event_id) <> 1)
    INSERT
    INTO experiments.violation_log(message)
    SELECT CASE
               WHEN (constraint_type = 'Response' OR constraint_type = 'Unary Response') AND
                    violation.target_event_count = 0 THEN
                   FORMAT(
                           'Temporary Violation %s o-->> %s: Event ID %s has 0 target events linked occurring after it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id)
               WHEN (constraint_type = 'Unary Response' AND violation.target_event_count > 1) THEN
                   FORMAT(
                           'Permanent Violation of %s o--> %s: Event ID %s has %s target events linked occurring after it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id,
                           violation.target_event_count)
               END
    FROM (SELECT *
          FROM wrap_item_unary_response_deliver_items) AS violation;


    -- Add more as needed
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_deliveritems_constraint_checking ON event_deliveritems;
CREATE TRIGGER trg_deliveritems_constraint_checking
    AFTER INSERT
    ON event_deliveritems
    FOR EACH STATEMENT
EXECUTE FUNCTION trg_func_for_event_deliveritems();




