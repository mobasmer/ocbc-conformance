from enum import Enum
import logging
import os
import traceback

from FullyFkCentricDbSchemaHandler import FullyFkCentricDbSchemaHandler
from PartiallyFkCentricDbSchemaHandler import PartiallyFkCentricDbSchemaHandler
from RelationalOCEL2DbSchemaHandler import RelationalOCEL2DbSchemaHandler


class CustomFormatter(logging.Formatter):
    def format(self, record):
        return record.msg


# Configure logging
logging.basicConfig(filename="app.log",
                    filemode="w",
                    level=logging.DEBUG,
                    format="%(levelname)s: %(message)s")

logger = logging.getLogger()
for handler in logger.handlers:
    handler.setFormatter(CustomFormatter())


class ProblemTypeEnum(Enum):
    TYPE1 = 1,
    TYPE2 = 2,
    TYPE3 = 3,
    TYPE4 = 4,
    TYPE5 = 5,
    TYPE6 = 6,
    TYPE7 = 7,
    TYPE8 = 8,
    TYPE9 = 9


def read_sql_file(file_path):
    """Read the SQL file and return the SQL query as a string."""
    with open(file_path, 'r') as file:
        return file.read()


def execute_file_with_multiple_queries(sql_script, type: ProblemTypeEnum, file_name, handler, should_count: bool):
    queries = sql_script.split(";")
    print(str(type.value))
    try:
        if type == ProblemTypeEnum.TYPE2:
            handler.handle_problem_type2(queries, file_name, should_count)
        if type == ProblemTypeEnum.TYPE4:
            handler.handle_problem_type4(queries, file_name, should_count)
        if type == ProblemTypeEnum.TYPE5:
            handler.handle_problem_type5(queries, file_name, should_count)
        if type == ProblemTypeEnum.TYPE6:
            handler.handle_problem_type6(queries, file_name, should_count)
        if type == ProblemTypeEnum.TYPE7:
            handler.handle_problem_type7(queries, file_name, should_count)
        if type == ProblemTypeEnum.TYPE8:
            handler.handle_problem_type8(queries, file_name, should_count)
        elif type == ProblemTypeEnum.TYPE9:
            handler.handle_problem_type9(queries, file_name, should_count)
    except Exception as e:
        logging.error(f"Error occurred in file: {file_name} - {e}")
        logging.error(traceback.format_exc())


def read_all_files_from_directory(directory):
    sql_files = {}
    try:
        if not os.path.isdir(directory):
            raise FileNotFoundError(f"Directory not found: {directory}")

        for filename in os.listdir(directory):
            sql_files[filename] = read_sql_file(directory + filename)
    except Exception as e:
        logging.error(f"Error reading files from directory: {e}")

    return sql_files


if __name__ == "__main__":
    # search paths:
    # search_path = 'ocel_100mb'
    # search_path = 'ocel_300mb'
    # search_path = 'ocel_600mb'
    # search_path = 'partially_fk_100mb'
    # search_path = 'partially_fk_300mb'
    # search_path = 'partially_fk_600mb'
    # search_path = 'fully_fk_100mb'
    search_path = 'fully_fk_300mb'
    # search_path = 'fully_fk_600mb'

    number_of_iterations = 3

    db = None
    if search_path.find('partially') == 0:
        db = 'partially-fk-centric-schema'
        handler = PartiallyFkCentricDbSchemaHandler(search_path)
    elif search_path.find('ocel') == 0:
        db = 'relational-ocel-2.0-schema'
        handler = RelationalOCEL2DbSchemaHandler(search_path)
    elif search_path.find('fully') == 0:
        db = 'fully-fk-centric-schema'
        handler = FullyFkCentricDbSchemaHandler(search_path)

    conformance_checking_root = '../sql/conformance-checking/' + db + '/'

    problem_type_paths = {
        "type2": read_all_files_from_directory(conformance_checking_root + "type2/"),
        "type4": read_all_files_from_directory(conformance_checking_root + "type4/"),
        "type5": read_all_files_from_directory(conformance_checking_root + "type5/"),
        "type6": read_all_files_from_directory(conformance_checking_root + "type6/"),
        "type7": read_all_files_from_directory(conformance_checking_root + "type7/"),
        "type8": read_all_files_from_directory(conformance_checking_root + "type8/"),
        "type9": read_all_files_from_directory(conformance_checking_root + "type9/"),
    }

    for i in range(number_of_iterations):
        for problem_type, files in problem_type_paths.items():
            for index, key in enumerate(files):
                # could count should be true only for the last file of the type problem
                should_count = index == len(files) - 1
                if problem_type == "type1":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE1, key, handler, should_count)
                if problem_type == "type2":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE2, key, handler, should_count)
                if problem_type == "type4":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE4, key, handler, should_count)
                if problem_type == "type5":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE5, key, handler, should_count)
                if problem_type == "type6":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE6, key, handler, should_count)
                if problem_type == "type7":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE7, key, handler, should_count)
                if problem_type == "type8":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE8, key, handler, should_count)
                elif problem_type == "type9":
                    execute_file_with_multiple_queries(files[key], ProblemTypeEnum.TYPE9, key, handler, should_count)

    handler.display_execution_times()
    logging.info("Number of iterations: " + str(number_of_iterations))
    logging.info("Schema: " + db)
