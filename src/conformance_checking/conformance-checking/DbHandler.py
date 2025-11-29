import logging
import psycopg2
from psycopg2 import OperationalError, ProgrammingError
import traceback

connection_string = "dbname='ocbc' user='root' password='1234' host='localhost' port='5432'"

query_execution_times = {}
execution_times_count = {}


class DbHandler:
    search_path = None

    def __init__(self, search_path):
        self.search_path = search_path
        logging.basicConfig(level=logging.WARNING)

    def execute_sql_script(self, sql_script, params=[]):
        """Execute the SQL script with the provided parameters."""
        conn_params = {
            "dbname": "ocbc",
            "user": "root",
            "password": "1234",
            "host": "localhost",
            "port": "5432",
            "options": f"-c search_path={self.search_path}"
        }
        sql_script = f"SET search_path TO {self.search_path}; " + sql_script
        try:
            with psycopg2.connect(**conn_params) as conn:
                with conn.cursor() as cursor:
                    cursor.execute(sql_script, params)
                    result = cursor.fetchall()
                    return result
        except (OperationalError, ProgrammingError) as e:
            logging.error("Technical error: %s", e, exc_info=True)
            logging.error(traceback.format_exc())

    def save_execution_times(self, key: str, exec_time_seconds: float, should_count):
        """Saves execution times. It counts only one time per problem type (e.g. it does not count if there are multiple files for the same type problem)"""

        if key not in query_execution_times:
            query_execution_times[key] = exec_time_seconds
        else:
            query_execution_times[key] = query_execution_times[key] + exec_time_seconds

        if should_count:
            if key not in execution_times_count:
                execution_times_count[key] = 1
            else:
                execution_times_count[key] = execution_times_count[key] + 1

    def display_execution_times(self):
        for key in query_execution_times:
            logging.info("Type Problem " + key + " execution time: " + str(
                query_execution_times[key] / execution_times_count.get(key)))
