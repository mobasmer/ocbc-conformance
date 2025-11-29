CREATE OR REPLACE FUNCTION run_behavioral_constraints()
    RETURNS void AS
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
         pick_item_unary_precedence_create_order AS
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
              HAVING COUNT(DISTINCT tar.event_id) <> 1),
         pick_item_unary_response_wrap_item AS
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
              HAVING COUNT(DISTINCT tar.event_id) <> 1),
         wrap_item_unary_response_deliver_items AS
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
                            violation.target_event_table_name,  violation.ref_event_table_name, violation.event_id)
               WHEN (constraint_type = 'Unary Precedence' AND violation.target_event_count > 1) THEN
                   FORMAT(
                           'Permanent Violation of %s -->o %s: Event ID %s has %s target events linked occurring before it.',
                           violation.target_event_table_name,  violation.ref_event_table_name, violation.event_id,
                           violation.target_event_count)
               WHEN constraint_type = 'Non Precedence' AND violation.target_event_count > 0 THEN
                   FORMAT(
                           'Permanent Violation of %s -x->o %s: Event ID %s has %s target events linked occurring before it.',
                           violation.target_event_table_name,  violation.ref_event_table_name, violation.event_id,
                           violation.target_event_count)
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
               WHEN (constraint_type = 'Non Response' AND violation.target_event_count > 0) THEN
                   FORMAT(
                           'Permanent Violation of %s o-x-> %s: Event ID %s has %s target events linked occurring after it.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id,
                           violation.target_event_count)
               WHEN constraint_type = 'Cooccurrence' AND violation.target_event_count < 1 THEN
                   FORMAT('Temporary Violation of Cooccurrence %s o--o %s: Event ID %s has %s target events linked.',
                          violation.ref_event_table_name, violation.target_event_table_name, violation.event_id,
                          violation.target_event_count)
               WHEN constraint_type = 'Non Cooccurrence' AND violation.target_event_count <> 0 THEN
                   FORMAT(
                           'Permanent Violation of Non Cooccurrence %s o-x-o %s: Event ID %s has %s target events linked.',
                           violation.ref_event_table_name, violation.target_event_table_name, violation.event_id,
                           violation.target_event_count)
               END
    FROM (SELECT *
          FROM create_order_response_pick_item
          UNION ALL
          SELECT *
          FROM pick_item_unary_precedence_create_order
          UNION ALL
          SELECT *
          FROM pick_item_unary_response_wrap_item
          UNION ALL
          SELECT *
          FROM wrap_item_unary_precedence_pick_item
          UNION ALL
          SELECT *
          FROM wrap_item_unary_response_deliver_items
          UNION ALL
          SELECT *
          FROM deliver_items_precedence_wrap_item) AS violation;
END;
$$ LANGUAGE plpgsql;
