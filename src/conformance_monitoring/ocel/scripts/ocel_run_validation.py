import json
import logging
from collections import deque

import psycopg2

logging.basicConfig(level=logging.INFO)

from src.conformance_monitoring.ocel.sql.constraints.deferrable_triggers.type9_problem_templates import \
    define_precendence_trigger_variant, define_response_constraint, define_constraint_insertion_function

def parse_ocbc_constraints(json_path):
    with open(json_path, 'r') as f:
        data = json.load(f)
    constraints = []
    for obj in data:
        constraint = {
            'reference_activity': obj.get('reference_activity'),
            'reference_object_type': obj.get('reference_object_type'),
            'target_activity': obj.get('target_activity'),
            'target_object_type': obj.get('target_object_type'),
            'constraint_type': obj.get('constraint_type')
        }
        constraints.append(constraint)
    return constraints

def define_ocbc_constraints():
    constraints = [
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
    return constraints

def define_triggers_for_constraints(conn, constraints):
    triggers = {}
    for constraint in constraints:
        if constraint['constraint_type'] in ['Unary Precedence', 'Precedence']:
            object_types = [constraint['reference_object_type'], constraint['target_object_type']] if constraint['target_object_type'] is not None else [constraint['reference_object_type']]
            trg_name, query = define_precendence_trigger_variant(conn, constraint["reference_activity"], constraint["target_activity"], object_types, constraint['constraint_type'])
        elif constraint['constraint_type'] in ['Unary Response', 'Response']:
            object_types = [constraint['reference_object_type'], constraint['target_object_type']] if constraint['target_object_type'] is not None else [constraint['reference_object_type']]
            trg_name, query = define_response_constraint(conn, constraint["reference_activity"], constraint["target_activity"],
                                               object_types, constraint['constraint_type'])
        else:
            raise ValueError(f"Unknown constraint type: {constraint['constraint_type']}")

        triggers[trg_name] = query

    return triggers

#def drop_triggers(cursor, triggers):
#    for trg_name in triggers.keys():
#        drop_query = f"DROP TRIGGER IF EXISTS {trg_name};"
#        cursor.execute(drop_query)

def drop_all_triggers(cursor, schema):
    cursor.execute("""
        SELECT tgname, relname
        FROM pg_trigger
        JOIN pg_class ON pg_trigger.tgrelid = pg_class.oid
        JOIN pg_namespace ON pg_class.relnamespace = pg_namespace.oid
        WHERE pg_namespace.nspname = %s AND NOT pg_trigger.tgisinternal;
    """, (schema,))

    drop_query = ""
    for trg_name, table_name in cursor.fetchall():
        drop_query += f'DROP TRIGGER IF EXISTS {trg_name} ON {table_name}; '
    if drop_query:
        cursor.execute(drop_query)

def execute_sql_script(cursor, script_path):
    with open(script_path, 'r') as f:
        sql = f.read()
        cursor.execute(sql)

def enable_triggers(cursor, path_to_scripts="../sql/constraints/"):
    execute_sql_script(cursor, path_to_scripts + 'type01_satisfied_object_model.sql')
    execute_sql_script(cursor, path_to_scripts + 'type03_monotinicity.sql')
    execute_sql_script(cursor, path_to_scripts + 'type06_relation_types.sql')
    execute_sql_script(cursor, path_to_scripts + 'type07_aoc_cardinalities_objects.sql')
    constraints = define_ocbc_constraints()
    define_triggers_for_constraints(cursor, constraints)


def run_ocel_validation(conn,
                        path_to_scripts:str="../sql/"):

    with conn.cursor() as cursor:
        cursor.execute('''SET client_min_messages = NOTICE;''')
        cursor.execute("SET search_path TO monitoring_base_table, cm_ocel_1gb;")
        logging.log(logging.INFO, 'Preparing clean state...')
        drop_all_triggers(cursor, "cm_ocel_1gb")
        execute_sql_script(cursor, path_to_scripts + 'event_insertion/ocel_cleanup_after_insertion.sql')

        logging.log(logging.INFO, 'Defining db functions...')
        #define_event_insertion_function(cursor)
        define_constraint_insertion_function(cursor)

        logging.log(logging.INFO, 'Defining triggers and functions for constraints...')
        enable_triggers(cursor, "../sql/constraints/deferrable_triggers/")
        logging.log(logging.INFO, f'Defined triggers...')

        logging.log(logging.INFO, f'Inserting events for validation...')
        execute_sql_script(cursor, path_to_scripts + 'event_insertion/validate_ocel_triggers.sql')

        logging.log(logging.INFO, 'Dropping triggers...')
        drop_all_triggers(cursor, 'cm_ocel_1gb')

        logging.log(logging.INFO, 'Deleting inserted objects/events...')
        execute_sql_script(cursor, path_to_scripts + 'event_insertion/' + 'ocel_cleanup_after_insertion.sql')

        logging.log(logging.INFO, 'Done...')

def main():
    with psycopg2.connect(
        host="localhost",
        port=5433,
        dbname="ocbc",
        user="root",
        password="1234"
    ) as conn:
        logging.log(logging.INFO, 'Connection established successfully...')

        logging.log(logging.INFO, 'Deleting timestamps from previous runs...')
        conn.autocommit = True
        conn.notices = deque(maxlen=1000)

        run_ocel_validation(conn)

        with open('notices.log', 'w') as f:
            for notice in conn.notices:
                f.write(notice.strip() + '\n')
                print(notice.strip())

if __name__ == "__main__":
    main()
