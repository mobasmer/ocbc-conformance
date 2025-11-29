-- =========================================
-- Foreign-key helper indexes
-- =========================================
SET search_path TO cm_ocel_1gb;
-- object.object_type → object_map_type(ocel_type)
CREATE INDEX IF NOT EXISTS idx_object_object_type
    ON cm_ocel_1gb.object (object_type);

-- event.ocel_type → event_map_type(ocel_type)
CREATE INDEX IF NOT EXISTS idx_event_ocel_type
    ON cm_ocel_1gb.event (ocel_type);

-- object_object.target_object_id → object(ocel_id)
-- (source_object_id is already the leftmost col of the PK btree)
CREATE INDEX IF NOT EXISTS idx_object_object_target_object_id
    ON cm_ocel_1gb.object_object (target_object_id);

-- event_object.ocel_object_id → object(ocel_id)
-- (ocel_event_id is already the leftmost col of the PK btree)
CREATE INDEX IF NOT EXISTS idx_event_object_object_id
    ON cm_ocel_1gb.event_object (ocel_object_id);


-- event_* tables: timestamp lookups/range scans
CREATE INDEX IF NOT EXISTS idx_event_createorder_time
   ON cm_ocel_1gb.event_createorder (ocel_time);

CREATE INDEX IF NOT EXISTS idx_event_pickitem_time
    ON cm_ocel_1gb.event_pickitem (ocel_time);

CREATE INDEX IF NOT EXISTS idx_event_wrapitem_time
    ON cm_ocel_1gb.event_wrapitem (ocel_time);

CREATE INDEX IF NOT EXISTS idx_event_deliveritems_time
    ON cm_ocel_1gb.event_deliveritems (ocel_time);


CREATE INDEX ON cm_ocel_1gb.response_constraint_status (reference_object, state, constraint_def);


