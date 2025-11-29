import logging

from DbHandler import DbHandler


class FullyFkCentricDbSchemaHandler(DbHandler):
    def __init__(self, search_path):
        super().__init__(search_path)
        logging.basicConfig(level=logging.WARNING)

    def handle_problem_type2(self, queries, file_name, should_count: bool):
        start_timestamp = None
        for index in range(len(queries) - 1):
            result = self.execute_sql_script(queries[index])
            if index == 0:
                start_timestamp = result[0][0]
            elif index == 1:
                if not (result is None or result == []):
                    logging.warning(
                        file_name + "  Type 2: There are source (or target) objects, which are left out " + str(result))
            elif index == 2:
                if index == len(queries) - 3 and not (result is None or result == []):
                    logging.warning(file_name + " Type 2: There are target objects, which are left out " + str(result))
            if index == len(queries) - 2:
                end_timestamp = result[0][0]
                self.save_execution_times('2', (end_timestamp - start_timestamp).total_seconds(), should_count)

    def handle_problem_type4(self, queries, file_name, should_count: bool):
        start_timestamp = None
        for index in range(len(queries) - 1):
            result = self.execute_sql_script(queries[index])
            if index == 0:
                start_timestamp = result[0][0]
            elif index == 1:
                if not result == []:
                    logging.warning(
                        file_name + " Type 4: event of wrong activity detected: " + str(result))
            if index == len(queries) - 2:
                end_timestamp = result[0][0]
                self.save_execution_times('4', (end_timestamp - start_timestamp).total_seconds(), should_count)

    def handle_problem_type5(self, queries, file_name, should_count: bool):
        start_timestamp = None
        for index in range(len(queries) - 1):
            result = self.execute_sql_script(queries[index])
            if index == 0:
                start_timestamp = result[0][0]
            elif index == 1:
                if result == []:
                    logging.warning(
                        file_name + " Type 5: No foreign key between create orders and orders: ")
            if index == 2:
                if result == []:
                    logging.warning(
                        file_name + " Type 5: No foreign key between pick items and lineitems: ")
            if index == 3:
                if result == []:
                    logging.warning(
                        file_name + " Type 5: No foreign key between wrap items and lineitems: ")
            if index == 4:
                if result == []:
                    logging.warning(
                        file_name + " Type 5: No foreign key between deliver items and deliveries: ")
            if index == len(queries) - 2:
                end_timestamp = result[0][0]
                self.save_execution_times('5', (end_timestamp - start_timestamp).total_seconds(), should_count)

    def handle_problem_type6(self, queries, file_name, should_count: bool):
        start_timestamp = None
        for index in range(len(queries) - 1):
            result = self.execute_sql_script(queries[index])
            if index == 0:
                start_timestamp = result[0][0]
            elif index == 1:
                if result == []:
                    logging.warning(
                        file_name + " Type 6: No foreign key between create orders and orders: ")
            if index == 2:
                if result == []:
                    logging.warning(
                        file_name + " Type 6: No foreign key between pick items and lineitems: ")
            if index == 3:
                if result == []:
                    logging.warning(
                        file_name + " Type 6: No foreign key between wrap items and lineitems: ")
            if index == 4:
                if result == []:
                    logging.warning(
                        file_name + " Type 6: No foreign key between deliver items and deliveries: ")
            if index == len(queries) - 2:
                end_timestamp = result[0][0]
                self.save_execution_times('6', (end_timestamp - start_timestamp).total_seconds(), should_count)

    def handle_problem_type7(self, queries, file_name, should_count: bool):
        start_timestamp = None
        for index in range(len(queries) - 1):
            result = self.execute_sql_script(queries[index])
            if index == 0:
                start_timestamp = result[0][0]
            elif index == 1:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 7: Order objects have an unexpected number of events (object identifier, object type, associated events): " + str(
                            result))
            if index == 2:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 7: Line item objects have an unexpected number of pick item events (object identifier, object type, nubmer associated events): " + str(
                            result))
            if index == 3:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 7: Line item objects have an unexpected number of wrap item events (object identifier, object type, nubmer associated events): " + str(
                            result))
            if index == 4:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 7: Delivery objects have an unexpected number events (object identifier, object type, nubmer associated events): " + str(
                            result))
            if index == len(queries) - 2:
                end_timestamp = result[0][0]
                self.save_execution_times('7', (end_timestamp - start_timestamp).total_seconds(), should_count)

    def handle_problem_type8(self, queries, file_name, should_count: bool):
        start_timestamp = None
        for index in range(len(queries) - 1):
            result = self.execute_sql_script(queries[index])
            if index == 0:
                start_timestamp = result[0][0]
            elif index == 1:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 8: Create order events do not have the expected number of order objects (event identifier, event type, nubmer associated object): " + str(
                            result))
            if index == 2:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 8: Pick Item events do not have the expected number linked line item objects (event identifier, event type, nubmer associated object): " + str(
                            result))
            if index == 3:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 8: Wrap Item events do not have the expected number linked line item objects (event identifier, event type, nubmer associated object): " + str(
                            result))
            if index == 4:
                if (not result == []):
                    logging.warning(
                        file_name + "Type 8: Deliver items events do not have the expected number linked delivery objects (event identifier, event type, nubmer associated object): " + str(
                            result))
            if index == len(queries) - 2:
                end_timestamp = result[0][0]
                self.save_execution_times('8', (end_timestamp - start_timestamp).total_seconds(), should_count)

    def handle_problem_type9(self, queries, file_name, should_count: bool):
        start_timestamp = None
        for index in range(len(queries) - 1):
            result = self.execute_sql_script(queries[index])
            if index == 0:
                start_timestamp = result[0][0]
            elif index == 1:
                if (not (result is None)):
                    for entry in result:
                        logging.warning(file_name + ": Type 9: " + str(entry))
            if index == len(queries) - 2:
                end_timestamp = result[0][0]
                self.save_execution_times('9', (end_timestamp - start_timestamp).total_seconds(), should_count)
