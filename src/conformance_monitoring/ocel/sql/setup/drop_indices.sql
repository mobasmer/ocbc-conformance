SET search_path to cm_ocel_1gb;

DROP INDEX IF EXISTS idx_object_object_type;
DROP INDEX IF EXISTS idx_event_ocel_type;
DROP INDEX IF EXISTS idx_object_object_target_object_id;
DROP INDEX IF EXISTS idx_event_object_object_id;
DROP INDEX IF EXIStS idx_event_createorder_time;
DROP INDEX IF EXISTS idx_event_pickitem_time;
DROP INDEX IF EXISTS idx_event_wrapitem_time;
DROP INDEX IF EXISTS idx_event_deliveritems_time;

