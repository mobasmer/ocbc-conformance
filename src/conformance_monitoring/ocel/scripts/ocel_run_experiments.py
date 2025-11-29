import itertools
import json
import logging
from collections import deque

from psycopg2 import sql

logging.basicConfig(level=logging.INFO)

from conformance_monitoring.ocel.sql.constraints.deferrable_triggers.type9_problem_templates import \
    define_precendence_trigger_variant, define_response_constraint, define_constraint_insertion_function

ocbc_constraints = [
    {
        'reference_activity': 'Create Order',
        'reference_object_type': 'Orders',
        'target_activity': 'Pick Item',
        'target_object_type': 'Line Item',
        'constraint_type': 'Response'
    },
    {
        'reference_activity': 'Pick Item',
        'reference_object_type': 'Line Item',
        'target_activity': 'Create Order',
        'target_object_type': 'Orders',
        'constraint_type': 'Unary Precedence'
    },
    {
        'reference_activity': 'Wrap Item',
        'reference_object_type': 'Line Item',
        'target_activity': 'Pick Item',
        'target_object_type': None,
        'constraint_type': 'Unary Precedence'
    },
    {
        'reference_activity': 'Pick Item',
        'reference_object_type': 'Line Item',
        'target_activity': 'Wrap Item',
        'target_object_type': None,
        'constraint_type': 'Unary Response'
    },
    {
        'reference_activity': 'Deliver Items',
        'reference_object_type': 'Delivery',
        'target_activity': 'Wrap Item',
        'target_object_type': 'Line Item',
        'constraint_type': 'Precedence'
    },
    {
        'reference_activity': 'Wrap Item',
        'reference_object_type': 'Line Item',
        'target_activity': 'Deliver Items',
        'target_object_type': 'Delivery',
        'constraint_type': 'Unary Response'
    },
]


def define_triggers_for_constraints(conn, constraints):
    triggers = {}
    for constraint in constraints:
        if constraint['constraint_type'] in ['Unary Precedence', 'Precedence']:
            object_types = [constraint['reference_object_type'], constraint['target_object_type']] if constraint[
                                                                                                          'target_object_type'] is not None else [
                constraint['reference_object_type']]
            trg_name, query = define_precendence_trigger_variant(conn, constraint["reference_activity"],
                                                                 constraint["target_activity"], object_types,
                                                                 constraint['constraint_type'])
        elif constraint['constraint_type'] in ['Unary Response', 'Response']:
            object_types = [constraint['reference_object_type'], constraint['target_object_type']] if constraint[
                                                                                                          'target_object_type'] is not None else [
                constraint['reference_object_type']]
            trg_name, query = define_response_constraint(conn, constraint["reference_activity"],
                                                         constraint["target_activity"],
                                                         object_types, constraint['constraint_type'])
        else:
            raise ValueError(f"Unknown constraint type: {constraint['constraint_type']}")

        triggers[trg_name] = query

    return triggers


def drop_all_triggers_and_constraint_functions(cursor, schema):
    cursor.execute("""
                   SELECT tgname, relname
                   FROM pg_trigger
                            JOIN pg_class ON pg_trigger.tgrelid = pg_class.oid
                            JOIN pg_namespace ON pg_class.relnamespace = pg_namespace.oid
                   WHERE pg_namespace.nspname = %s
                     AND NOT pg_trigger.tgisinternal;
                   """, (schema,))

    drop_query = ""
    for trg_name, table_name in cursor.fetchall():
        drop_query += f'DROP TRIGGER IF EXISTS {trg_name} ON {schema}.{table_name}; '

    if drop_query:
        cursor.execute(drop_query)

    cursor.execute("""
                   SELECT CASE prokind
                              WHEN 'f' THEN 'FUNCTION'
                              WHEN 'p' THEN 'PROCEDURE'
                              WHEN 'w' THEN 'FUNCTION' -- window function (rarely applicable)
                       -- ELSE NULL              -- not possible in pg 11
                              END                                   AS drop_type,
                          n.nspname,
                          p.proname,
                          pg_get_function_identity_arguments(p.oid) as func_args
                   FROM pg_proc p
                            JOIN pg_namespace n ON n.oid = p.pronamespace
                   WHERE n.nspname = %s -- schema name here!
                     AND prokind = ANY ('{f,p,w}')
                     AND p.proname NOT LIKE 'uuid%%'
                     AND n.nspname NOT IN ('pg_catalog', 'information_schema');
                   """
                   , (schema,))

    # Step 2: execute each DROP FUNCTION command
    for cmd in cursor.fetchall():
        # print("Running:", cmd)
        drop_sql = sql.SQL("DROP {objtype} {schema}.{func}({args}) CASCADE;").format(
            objtype=sql.SQL(cmd[0]),  # e.g. FUNCTION
            schema=sql.Identifier(cmd[1]),  # schema name
            func=sql.Identifier(cmd[2]),  # function name
            args=sql.SQL(cmd[3])  # argument list already as text
        )
        cursor.execute(drop_sql)

    cursor.execute("""
        SELECT 'DEALLOCATE "' || name || '";'
        FROM pg_prepared_statements;""")

    deallocates = cursor.fetchall()
    deallocate_query= ""
    for (deallocate_sql,) in deallocates:
        deallocate_query += deallocate_sql + " "
    if deallocate_query:
        cursor.execute(deallocate_query)

def execute_sql_script(cursor, script_path):
    with open(script_path, 'r') as f:
        sql = f.read()
        cursor.execute(sql)


def enable_constraint_checks(cursor, constraint_type: str, active_constraint: str,
                             path_to_scripts="conformance_monitoring/ocel/sql/constraints/"):
    constraint_path = path_to_scripts + constraint_type + '/'

    if constraint_type == 'deferrable_triggers':
        define_constraint_insertion_function(cursor)
    if active_constraint == "type01":
        execute_sql_script(cursor, constraint_path + 'type01_satisfied_object_model.sql')
    elif active_constraint == "type03":
        execute_sql_script(cursor, constraint_path + 'type03_monotinicity.sql')
    elif active_constraint == "type06":
        execute_sql_script(cursor, constraint_path + 'type06_relation_types.sql')
    elif active_constraint == "type07":
        execute_sql_script(cursor, constraint_path + 'type07_aoc_cardinalities_objects.sql')
    elif active_constraint == "type08":
        execute_sql_script(cursor, constraint_path + 'type08_aoc_cardinalities_activities.sql')
    elif active_constraint == "type09":
        if constraint_type == "deferrable_triggers":
            define_triggers_for_constraints(cursor, ocbc_constraints)
        else:
            execute_sql_script(cursor, constraint_path + 'type09_behavioral_constraints.sql')
    elif active_constraint == "all":
        execute_sql_script(cursor, constraint_path + 'type01_satisfied_object_model.sql')
        execute_sql_script(cursor, constraint_path + 'type03_monotinicity.sql')
        execute_sql_script(cursor, constraint_path + 'type06_relation_types.sql')
        execute_sql_script(cursor, constraint_path + 'type07_aoc_cardinalities_objects.sql')
        execute_sql_script(cursor, constraint_path + 'type08_aoc_cardinalities_activities.sql')

        if constraint_type == "deferrable_triggers":
            define_triggers_for_constraints(cursor, ocbc_constraints)
        else:
            execute_sql_script(cursor, constraint_path + 'type09_behavioral_constraints.sql')

    if constraint_type == "functions":
        execute_sql_script(cursor, constraint_path + 'check_constraint_functions.sql')


def run_ocel_experiment(conn,
                        experiment_id: int,
                        batch_size: int,
                        insert_mode: str = "bulk",
                        constraint_type: str = "none",
                        dirty: bool = False,
                        active_constraint: str = "none",
                        selection_limit: int = 1000,
                        path_to_scripts: str = "conformance_monitoring/ocel/sql/event_insertion/"):
    with conn.cursor() as cursor:
        cursor.execute("SELECT current_schema();")
        schema = cursor.fetchone()[0]
        logging.log(logging.INFO, 'Using schema: %s', (schema,))

        logging.log(logging.INFO, 'Preparing clean state...')
        logging.log(logging.INFO, 'Deleting functions and triggers...')
        drop_all_triggers_and_constraint_functions(cursor, schema)
        logging.log(logging.INFO, 'Deleting db entries...')
        execute_sql_script(cursor, path_to_scripts + 'ocel_cleanup_after_insertion.sql')
        conn.commit()

        if constraint_type != "none":
            logging.log(logging.INFO, 'Defining triggers and functions for constraints...')
            enable_constraint_checks(cursor, constraint_type, active_constraint, "conformance_monitoring/ocel/sql/constraints/")
            logging.log(logging.INFO, f'Defined triggers...')

        logging.log(logging.INFO, f'Inserting events for batch size {batch_size}...')

        if insert_mode == "bulk":
            execute_sql_script(cursor, path_to_scripts + 'ocel_05_bulk_insert_events_and_objects_by_orders_batches.sql')
            cursor.execute("CALL cm_ocel_1gb.bulk_insert_events_batching_selected_orders(%s, %s, %s);",
                           (experiment_id, batch_size, dirty))
            #execute_sql_script(cursor, path_to_scripts + 'ocel_05_bulk_insert_events_and_objects_by_orders.sql')
            #cursor.execute("CALL bulk_insert_events_by_orders(%s, %s, %s, %s);", (experiment_id, batch_size, order_percent, dirty))
            #execute_sql_script(cursor, path_to_scripts + 'ocel_05_bulk_insert_events_and_objects.sql')
            #cursor.execute("CALL bulk_insert_events(%s, %s, %s, %s);", (experiment_id, batch_size, num_events, dirty))
        else:
            #execute_sql_script(cursor, path_to_scripts + 'ocel_05_insert_events_and_objects.sql')
            #cursor.execute("CALL sort_and_insert(%s, %s, %s);", (batch_size, num_events, dirty, experiment_id))
            # TODO adapt if needed
            execute_sql_script(cursor, path_to_scripts + 'ocel_05_insert_events_and_objects_by_orders.sql')
            cursor.execute("CALL cm_ocel_1gb.insert_events_by_orders(%s, %s, %s);", (experiment_id, batch_size, dirty))
            #execute_sql_script(cursor, path_to_scripts + 'ocel_05_insert_events_and_objects_by_orders_batches.sql')
            #cursor.execute("CALL cm_ocel_1gb.insert_events_batching_selected_orders(%s, %s, %s, %s);", (experiment_id, batch_size, order_percent, dirty))

        # logging.log(logging.INFO, 'Dropping triggers...')
        # drop_all_triggers_and_constraint_functions(cursor, schema)
        # conn.commit()

        # logging.log(logging.INFO, 'Deleting inserted objects/events...')
        # execute_sql_script(cursor, path_to_scripts + 'ocel_cleanup_after_insertion.sql')

    logging.log(logging.INFO, 'Done...')
