import itertools
import subprocess
import time
from collections import deque
from ftplib import print_line

import psycopg2
import logging

from conformance_monitoring.evaluation.create_plots import plot_batch_time_diffs
from conformance_monitoring.ocel.scripts.ocel_run_experiments import run_ocel_experiment
from conformance_monitoring.fk.scripts.fk_run_experiments import run_fk_experiment
from psycopg2 import errors

logging.basicConfig(level=logging.DEBUG)

def restart_container(name: str):
    result = subprocess.run(
        ["docker", "restart", name],
        capture_output=True,
        text=True
    )

    time.sleep(10)
    if result.returncode != 0:
        raise RuntimeError(f"Failed to restart container: {result.stderr.strip()}")
    return result.stdout.strip()

def main():
        schema = 'OCEL'
        selection_limit = 10000  # in this case: limit num of orders (1 order ~ 10-20 events?) + it's fixed because of
            # table with selected orders
        batch_sizes = [1000, 1500] # [500, 1000, 1500]#[500, 1000, 1500] # in this case: batch sizes in number of cases
        insert_modes = ["bulk"]  # test single separately with deferrable triggers
        constraint_types = ['deferrable_triggers'] #['none', 'functions', 'statement_triggers']

        active_constraints = ['all'] #['none', 'type01', 'type03', 'type06', 'type07', 'type08', 'type09', 'all']
        log_states = [True]
        insert_selection = 'orders-batching-orders'
        num_runs = 1

        for i_run in range(num_runs):
            experiment_ids = []

            # Run conformance monitoring experiments with OCEL schema
            logging.log(logging.INFO, f'Run experiment with {schema} schema...')
            for batch_size, insert_mode, active_constraint, constraint_type, dirty in itertools.product(batch_sizes,
                                                                                                        insert_modes,
                                                                                                        active_constraints,
                                                                                                        constraint_types,
                                                                                                        log_states):

                restart_container('ocbcdb')

                if (insert_mode == "single" and constraint_type != 'deferrable_triggers') or (
                        constraint_type == 'none' and active_constraint != 'none') or (
                        constraint_type != 'none' and active_constraint == 'none') or (
                        batch_size != 1000 and active_constraint != 'all' and active_constraint != 'none'
                ):
                    # single insertion only sensible with deferrable triggers / only need to check once for no constraints /
                    # do not need to check non-active constraints for constraint types other than 'none'
                    # only need to check active constraints other than 'all' for batch size 10000 (all constraints)
                    continue

                try:
                    logging.log(logging.INFO, 'Establishing...')
                    conn = psycopg2.connect(
                        host="localhost",
                        port=5433,
                        dbname="ocbc",
                        user="root",
                        password="1234")

                    logging.log(logging.INFO, 'Connection established successfully...')
                    conn.autocommit = True
                    conn.notices = deque(maxlen=10000)


                    with conn.cursor() as cursor:
                        cursor.execute(f"SET search_path TO cm_{schema.lower()}_1gb;")
                        cursor.execute(f"""DROP EXTENSION IF EXISTS \"uuid-ossp\" CASCADE;
                        CREATE EXTENSION IF NOT EXISTS \"uuid-ossp\" WITH SCHEMA cm_{schema.lower()}_1gb;""")
                        cursor.execute(f"SET lock_timeout = '120s';")
                        cursor.execute(f"SET statement_timeout = '3000s';")

                        cursor.execute(
                            '''INSERT INTO experiments.setup(batch_size, selection_limit, active_constraints,
                                                             constraint_type,
                                                             dirty,
                                                             insert_mode, oced_schema, insert_selection)
                               VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                               RETURNING experiment_id''',
                            (batch_size, selection_limit, active_constraint, constraint_type, dirty, insert_mode, schema,
                             insert_selection))

                        experiment_id = cursor.fetchone()[0]
                        logging.log(logging.INFO,
                                    'Starting experiment with batch size %s, insert mode %s, constraint type %s, active constraints %s, dirty %s, schema %s...',
                                    batch_size, insert_mode, constraint_type, active_constraint, dirty, schema)
                        if schema == 'OCEL':
                            run_ocel_experiment(conn,
                                                experiment_id=experiment_id,
                                                selection_limit=selection_limit,
                                                batch_size=batch_size,
                                                insert_mode=insert_mode,
                                                constraint_type=constraint_type,
                                                active_constraint=active_constraint,
                                                dirty=dirty)
                        else:
                            run_fk_experiment(conn,
                                                experiment_id=experiment_id,
                                                selection_limit=selection_limit,
                                                batch_size=batch_size,
                                                insert_mode=insert_mode,
                                                constraint_type=constraint_type,
                                                active_constraint=active_constraint,
                                                dirty=dirty)
                        cursor.execute("UPDATE experiments.setup SET valid_run = TRUE WHERE experiment_id = %s;",
                                       (experiment_id,))

                        cursor.close()
                        conn.close()
                        logging.log(logging.INFO,
                                    'Finished experiment with batch size %s, insert mode %s, constraint type %s, active constraints %s, dirty %s...',
                                    batch_size, insert_mode, constraint_type, active_constraint, dirty)

                except errors.LockNotAvailable as e:
                    for notice in conn.notices:
                        print_line(notice)
                    logging.log(logging.INFO,
                                'Connection error due to lock occurred during experiment with batch size %s, insert mode %s, constraint type %s, active constraints %s, dirty %s, schema %s...',
                                batch_size, insert_mode, constraint_type, active_constraint, dirty, schema)
                    raise
                except Exception as e:
                    for notice in conn.notices:
                        print_line(notice)
                    logging.log(logging.INFO,
                                'Connection error occurred during experiment with batch size %s, insert mode %s, constraint type %s, active constraints %s, dirty %s, schema %s...',
                                batch_size, insert_mode, constraint_type, active_constraint, dirty, schema)
                    logging.log(logging.INFO, f'Error message: {e}')

if __name__ == '__main__':
    main()
