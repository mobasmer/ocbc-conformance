-- target: order
-- source:lineitem
-- problem is that object type is also an identifier
-- we can assume that the entries in the object_object table changed


-- % TODO: imporatnt:
-- % Idea: check the \textbf{ocel\_time} that is stored into the event table and compare it to the one stored into the object tables. Maybe this is a way to track the changed of the log.



-- Type change -> it is enouhg, becasue if the qualifier is mathcing, then all the target and source object are knwon
-- SELECT * 
-- FROM event_createOrder co
-- JOIN event_object eo ON eo.ocel_event_id = co.ocel_id
-- -- we assume that the qualifier did not change -> only object_type has changed. We assume this, becaue we have a composite PK and the object id is not globally unique
-- JOIN object_object oo ON oo.qualifier = 'Belongs to' AND oo.target_object_id = eo.ocel_object_id
-- WHERE oo.target_object_type != 'ORDERS' OR oo.source_object_type != 'LINEITEM';




-- 

-- WITH created_orders AS (
--     SELECT eo.ocel_object_id AS object_id, 
--            co.ocel_id AS create_order_event, 
--            co.ocel_time AS create_order_time
--     FROM event_createOrder co
--     JOIN event_object eo ON co.ocel_id = eo.ocel_event_id AND eo.object_type = 'ORDERS'
-- ),
-- expected_objects AS (
--     SELECT oo.source_object_id AS source_object_id,
--            oo.target_object_id AS target_object_id
--     FROM object_object oo
--     JOIN created_orders co ON oo.target_object_id = co.object_id
-- ),
-- picked_items AS (
--     SELECT eo.ocel_object_id AS object_id
--     FROM event_pickItem pi
--     JOIN event_object eo ON pi.ocel_id = eo.ocel_event_id AND eo.object_type = 'LINEITEM'
-- )
-- -- Find lineitems, that are expected, but not present => this means that the objects changed
-- SELECT eo.target_object_id, eo.source_object_id, co.create_order_event, co.create_order_time
-- FROM expected_objects eo
-- LEFT JOIN picked_items pi ON eo.source_object_id = pi.object_id
-- LEFT JOIN created_orders co ON eo.target_object_id = co.object_id
-- WHERE pi.object_id IS NULL;


-- SELECT * 
-- FROM object_object oo
-- LEFT JOIN orders o ON oo.target_object_id = o.o_orderkey
-- LEFT JOIN lineitem li ON oo.source_object_id = li_lineitemkey
-- LEFT JOIN event_object co_ev_obj ON co_ev_obj.ocel_object_id = o.o_orderkey AND co_ev_obj.object_type = 'ORDERS'
-- LEFT JOIN event_object pi_ev_obj ON pi_ev_obj.ocel_object_id = li.li_lineitemkey AND co_ev_obj.object_type = 'LINEITEM'
-- LEFT JOIN event_createOrder co ON co.ocel_id = co_ev_obj.ocel_event_id
-- LEFT JOIN event_pickItem pi ON pi.ocel_id = pi_ev_obj.ocel_event_id
-- WHERE pi.ocel_time < co.ocel_time OR pi.ocel_id is NULL OR co.ocel_id is NULL;