DROP TABLE IF EXISTS monitoring_base_table.selected_orders;
CREATE TABLE IF NOT EXISTS monitoring_base_table.selected_orders AS
    SELECT o_orderkey FROM monitoring_base_table.orders TABLESAMPLE SYSTEM(1) REPEATABLE (22);

DROP TABLE IF EXISTS monitoring_base_table.events_for_insertion;
CREATE TABLE IF NOT EXISTS monitoring_base_table.events_for_insertion AS
WITH deliveries_for_orders AS
         (SELECT so.o_orderkey AS orderkey, li.l_deliverykey AS deliverykey
          FROM monitoring_base_table.selected_orders so
                   JOIN monitoring_base_table.lineitem li ON
              so.o_orderkey = li.l_orderkey
          WHERE li.l_deliverykey IS NOT NULL),
     selected_create_order_events AS
         (SELECT ei.*
          FROM monitoring_base_table.eventlog_insert ei
          WHERE ei.order_id IN (SELECT so.o_orderkey FROM monitoring_base_table.selected_orders so)
            AND ei.event_name = 'Create Order'),
     selected_item_events AS
         (SELECT ei.*
          FROM monitoring_base_table.eventlog_insert ei
          WHERE ei.lineitem_id IN (SELECT li.li_lineitemkey
                                   FROM monitoring_base_table.selected_orders so
                                            JOIN monitoring_base_table.lineitem li ON
                                       so.o_orderkey = li.l_orderkey)
            AND (ei.event_name = 'Pick Item' OR ei.event_name = 'Wrap Item')),
     selected_delivery_events AS
         (SELECT ei.event_id,
                 ei.event_name,
                 ei.event_timestamp,
                 dfo.orderkey AS order_id,
                 ei.li_linenumber,
                 ei.lineitem_id,
                 ei.d_deliverykey
          FROM monitoring_base_table.eventlog_insert ei
                   JOIN deliveries_for_orders dfo ON dfo.deliverykey = ei.d_deliverykey
          WHERE ei.event_name = 'Deliver Items')
    (SELECT *
     FROM (SELECT *
           FROM selected_create_order_events
           UNION
           SELECT *
           FROM selected_item_events
           UNION
           SELECT *
           FROM selected_delivery_events)
              AS all_events
     ORDER BY all_events.event_timestamp ASC);

DROP TABLE IF EXISTS monitoring_base_table.events_for_insertion_noisy;
CREATE TABLE IF NOT EXISTS monitoring_base_table.events_for_insertion_noisy AS
WITH deliveries_for_orders AS
         (SELECT DISTINCT so.o_orderkey AS orderkey, li.l_deliverykey AS deliverykey
          FROM monitoring_base_table.selected_orders so
                   JOIN monitoring_base_table.lineitem li ON
              so.o_orderkey = li.l_orderkey
          WHERE li.l_deliverykey IS NOT NULL),
     partition_size AS
         (SELECT COUNT(*)                                AS num_sel_orders,
                 (COUNT(*) / 100 * 5)::int AS ps
          FROM monitoring_base_table.selected_orders),
     dirty_orders_no_delivery_for_event AS
         (SELECT so.o_orderkey
          FROM monitoring_base_table.selected_orders so
          ORDER BY random()
          LIMIT (SELECT ps FROM partition_size)),
--                  (SELECT so.o_orderkey
--                   FROM selected_orders so
--                   TABLESAMPLE system(percent_pollute) REPEATABLE (random_seed)),
     dirty_orders_no_pick_item_events AS
         (SELECT so.o_orderkey
          FROM monitoring_base_table.selected_orders so
          ORDER BY random()
          LIMIT (SELECT ps FROM partition_size) OFFSET (SELECT ps FROM partition_size)),
--                  (SELECT so.o_orderkey
--                   FROM (SELECT * FROM selected_orders EXCEPT SELECT * FROM dirty_orders_no_delivery_for_event) so
--                   TABLESAMPLE system((SELECT ps::float / (num_sel_orders - ps) * 100 FROM partition_size)) REPEATABLE (random_seed)),
     dirty_orders_multiple_linked AS
         (SELECT so.o_orderkey
          FROM monitoring_base_table.selected_orders so
          ORDER BY random()
          LIMIT (SELECT ps FROM partition_size) OFFSET (SELECT 2 * ps FROM partition_size)),
--                  (SELECT so.o_orderkey
--                   FROM ((SELECT * FROM selected_orders EXCEPT SELECT * FROM dirty_orders_no_delivery_for_event) EXCEPT SELECT * from dirty_orders_no_pick_item_events) so
--                   TABLESAMPLE system((SELECT ps::float / (num_sel_orders - 2*ps) * 100 FROM partition_size)) REPEATABLE (random_seed)),
     create_order_events AS
         (SELECT *
          FROM monitoring_base_table.eventlog_insert ei
          WHERE ei.order_id IN (SELECT so.o_orderkey FROM monitoring_base_table.selected_orders so)
            AND ei.event_name = 'Create Order'),
     noisy_create_order_events
         AS -- adding these events again, simulating duplicate recorded events for certain orders
         (SELECT *
          FROM monitoring_base_table.eventlog_insert ei
          WHERE ei.order_id IN (SELECT so.o_orderkey FROM dirty_orders_multiple_linked so)
            AND ei.event_name = 'Create Order'),
     pick_item_events AS
         (SELECT *
          FROM monitoring_base_table.eventlog_insert ei
          WHERE ei.lineitem_id IN (SELECT li.li_lineitemkey
                                   FROM (SELECT *
                                         FROM monitoring_base_table.selected_orders
                                         EXCEPT
                                         SELECT *
                                         FROM dirty_orders_no_pick_item_events) so
                                            JOIN monitoring_base_table.lineitem li
                                                 ON -- insert pick item events except for the polluted orders
                                                     so.o_orderkey = li.l_orderkey)
            AND ei.event_name = 'Pick Item'),
     wrap_item_events AS
         (SELECT ei.*
          FROM monitoring_base_table.eventlog_insert ei
          WHERE ei.lineitem_id IN (SELECT li.li_lineitemkey
                                   FROM monitoring_base_table.selected_orders so
                                            JOIN monitoring_base_table.lineitem li ON
                                       so.o_orderkey = li.l_orderkey)
            AND ei.event_name = 'Wrap Item'),
     delivery_events AS
         (SELECT event_id,
                 event_name,
                 event_timestamp,
                 dfo.orderkey               AS order_id,
                 ei.li_linenumber,
                 ei.lineitem_id,
                 CASE
                     WHEN dfo.orderkey IN (SELECT * FROM dirty_orders_no_delivery_for_event) THEN NULL
                     ELSE d_deliverykey END AS d_deliverykey -- delete delivery id for events relating to polluted orders
          FROM monitoring_base_table.eventlog_insert ei
                   JOIN deliveries_for_orders dfo ON dfo.deliverykey = ei.d_deliverykey
          WHERE ei.event_name = 'Deliver Items')
    (SELECT *
     FROM (SELECT *
           FROM create_order_events
           UNION ALL
           SELECT *
           FROM noisy_create_order_events
           UNION ALL
           SELECT *
           FROM pick_item_events
           UNION ALL
           SELECT *
           FROM wrap_item_events
           UNION ALL
           SELECT *
           FROM delivery_events)
              AS all_events
     ORDER BY all_events.event_timestamp ASC);

DROP TABLE IF EXISTS monitoring_base_table.events_for_insertion_noisy_fk;
CREATE TABLE IF NOT EXISTS monitoring_base_table.events_for_insertion_noisy_fk AS
    WITH deliveries_for_orders AS
             (SELECT DISTINCT so.o_orderkey AS orderkey, li.l_deliverykey AS deliverykey
              FROM monitoring_base_table.selected_orders so
                       JOIN monitoring_base_table.lineitem li ON
                  so.o_orderkey = li.l_orderkey
              WHERE li.l_deliverykey IS NOT NULL),
         partition_size AS
             (SELECT COUNT(*)                                AS num_sel_orders,
                     (COUNT(*) / 100 * 5)::int AS ps
              FROM monitoring_base_table.selected_orders),
--                  (SELECT so.o_orderkey
--                   FROM selected_orders so
--                   TABLESAMPLE system(percent_pollute) REPEATABLE (random_seed)),
         dirty_orders_no_pick_item_events AS
             (SELECT so.o_orderkey
              FROM monitoring_base_table.selected_orders so
              ORDER BY random()
              LIMIT (SELECT ps FROM partition_size)),
--                  (SELECT so.o_orderkey
--                   FROM (SELECT * FROM selected_orders EXCEPT SELECT * FROM dirty_orders_no_delivery_for_event) so
--                   TABLESAMPLE system((SELECT ps::float / (num_sel_orders - ps) * 100 FROM partition_size)) REPEATABLE (random_seed)),
         dirty_orders_multiple_linked AS
             (SELECT so.o_orderkey
              FROM monitoring_base_table.selected_orders so
              ORDER BY random()
              LIMIT (SELECT ps FROM partition_size) OFFSET (SELECT ps FROM partition_size)),
--                  (SELECT so.o_orderkey
--                   FROM ((SELECT * FROM selected_orders EXCEPT SELECT * FROM dirty_orders_no_delivery_for_event) EXCEPT SELECT * from dirty_orders_no_pick_item_events) so
--                   TABLESAMPLE system((SELECT ps::float / (num_sel_orders - 2*ps) * 100 FROM partition_size)) REPEATABLE (random_seed)),
         create_order_events AS
             (SELECT *
              FROM monitoring_base_table.eventlog_insert ei
              WHERE ei.order_id IN (SELECT so.o_orderkey FROM monitoring_base_table.selected_orders so)
                AND ei.event_name = 'Create Order'),
         noisy_create_order_events
             AS -- adding these events again, simulating duplicate recorded events for certain orders
             (SELECT *
              FROM monitoring_base_table.eventlog_insert ei
              WHERE ei.order_id IN (SELECT so.o_orderkey FROM dirty_orders_multiple_linked so)
                AND ei.event_name = 'Create Order'),
         pick_item_events AS
             (SELECT *
              FROM monitoring_base_table.eventlog_insert ei
              WHERE ei.lineitem_id IN (SELECT li.li_lineitemkey
                                       FROM (SELECT *
                                             FROM monitoring_base_table.selected_orders
                                             EXCEPT
                                             SELECT *
                                             FROM dirty_orders_no_pick_item_events) so
                                                JOIN monitoring_base_table.lineitem li
                                                     ON -- insert pick item events except for the polluted orders
                                                         so.o_orderkey = li.l_orderkey)
                AND ei.event_name = 'Pick Item'),
         wrap_item_events AS
             (SELECT *
              FROM monitoring_base_table.eventlog_insert ei
              WHERE ei.lineitem_id IN (SELECT li.li_lineitemkey
                                       FROM monitoring_base_table.selected_orders so
                                                JOIN monitoring_base_table.lineitem li ON
                                           so.o_orderkey = li.l_orderkey)
                AND ei.event_name = 'Wrap Item'),
         delivery_events AS
             (SELECT event_id,
                     event_name,
                     event_timestamp,
                     dfo.orderkey               AS order_id,
                     ei.li_linenumber,
                     ei.lineitem_id,
                     ei.d_deliverykey AS d_deliverykey
--                       CASE
--                           WHEN dfo.orderkey IN (SELECT * FROM dirty_orders_no_delivery_for_event) THEN NULL
--                           ELSE d_deliverykey END AS d_deliverykey -- delete delivery id for events relating to polluted orders
              FROM monitoring_base_table.eventlog_insert ei
                       JOIN deliveries_for_orders dfo ON dfo.deliverykey = ei.d_deliverykey
              WHERE ei.event_name = 'Deliver Items')
        (SELECT *
         FROM (SELECT *
               FROM create_order_events
               UNION ALL
               SELECT *
               FROM noisy_create_order_events
               UNION ALL
               SELECT *
               FROM pick_item_events
               UNION ALL
               SELECT *
               FROM wrap_item_events
               UNION ALL
               SELECT *
               FROM delivery_events)
                  AS all_events
         ORDER BY all_events.event_timestamp ASC);

CREATE INDEX efi_idx_orderid_ts ON monitoring_base_table.events_for_insertion (order_id, event_timestamp);
CREATE INDEX efin_idx_orderid_ts ON monitoring_base_table.events_for_insertion_noisy (order_id, event_timestamp);
CREATE INDEX efinfk_idx_orderid_ts ON monitoring_base_table.events_for_insertion_noisy_fk (order_id, event_timestamp);