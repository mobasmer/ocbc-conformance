import matplotlib.pyplot as plt
import numpy as np
import seaborn as sns
from scipy.stats import shapiro
import pandas as pd
from scipy.stats import friedmanchisquare
from scipy.stats import linregress

# Set font size
SMALL_SIZE = 22
MEDIUM_SIZE = 24
BIGGER_SIZE = 26

plt.rc('font', size=SMALL_SIZE)  # controls default text sizes
plt.rc('axes', titlesize=SMALL_SIZE)  # fontsize of the axes title
plt.rc('axes', labelsize=SMALL_SIZE)  # fontsize of the x and y labels
plt.rc('xtick', labelsize=SMALL_SIZE)  # fontsize of the tick labels
plt.rc('ytick', labelsize=SMALL_SIZE)  # fontsize of the tick labels
plt.rc('legend', fontsize=SMALL_SIZE)  # legend fontsize
plt.rc('figure', titlesize=BIGGER_SIZE)  # fontsize of the figure title

plt.rcParams['pdf.fonttype'] = 42
plt.rcParams['ps.fonttype'] = 42

#schema_name = 'Relational OCEL 2.0 Schema'
#schema_name = 'OCEL'
schema_name = 'FK'


def percentage_change_beginning_base(a, b):
    """
    calculates the percentage change
    """
    return str(((b - a) / a) * 100)


def clalc_percentage_change_for_array_of_3_values(arr, type_problem):
    """
    calculates the percentage change for array of 3 values
    """
    print(type_problem + " SMALL - MEDIUM " + percentage_change_beginning_base(arr[0], arr[1]))
    print(type_problem + " MEDIUM - LARGE " + percentage_change_beginning_base(arr[1], arr[2]))
    print(type_problem + " SMALL - LARGE " + percentage_change_beginning_base(arr[0], arr[2]))


data_sizes = ['SMALL', 'MEDIUM', 'LARGE']

# Fully Foreign Key-Centric Schema
fk_tp2 = [0.265472, 0.8425339999999998, 3.179167]
fk_tp4 = [0.02831966666666667, 0.032585, 0.03658366666666667]
fk_tp5 = [0.06692033333333333, 0.10908000000000001, 0.07045566666666668]
fk_tp6 = [0.06621133333333333, 0.06491533333333332, 0.08487166666666666]
fk_tp7 = [1.290086, 4.233168666666667, 8.704563666666667]
fk_tp8 = [1.6551573333333334, 12.274294333333332, 35.16627666666667]
fk_tp9 = [7.793634, 25.201540999999995, 59.76581466666667]

# Relational OCEL 2.0 Schema
ocel_tp2 = [13.482402333333333, 50.27687900000001, 93.23574200000002]
ocel_tp4 = [0.03411933333333333, 0.05042533333333334, 0.09744766666666667]
ocel_tp5 = [0.8018733333333333, 2.223886333333333, 5.018041666666666]
ocel_tp6 = [2.153862333333333, 9.165582333333335, 18.95921]
ocel_tp7 = [7.500530666666666, 18.130128000000003, 36.583717]
ocel_tp8 = [5.495272, 14.016018333333333, 28.497938]
ocel_tp9 = [19.93757066666667, 69.395689, 147.72119199999997]

# Partially Foreign Key-Centric Schema
# tp2 = [0.3580096666666667, 0.7910863333333332, 3.3891683333333327]
# tp4 = [0.03890166666666667, 0.05761633333333333, 0.17231933333333335]
# tp5 = [0.8941463333333334, 2.6971556666666667, 7.090934999999999]
# tp6 = [2.852748666666667, 8.086228666666667, 19.772227333333333]
# tp7 = [5.436631666666667, 17.829787, 40.469602]
# tp8 = [3.9427376666666665, 12.840667666666667, 23.349789333333334]
# tp9 = [21.87860933333334, 108.99213333333334, 135.07528233333338]


# clalc_percentage_change_for_array_of_3_values(tp2, "TP2")
# clalc_percentage_change_for_array_of_3_values(tp4, "TP4")
# clalc_percentage_change_for_array_of_3_values(tp5, "TP5")
# clalc_percentage_change_for_array_of_3_values(tp6, "TP6")
# clalc_percentage_change_for_array_of_3_values(tp7, "TP7")
# clalc_percentage_change_for_array_of_3_values(tp8, "TP8")
# clalc_percentage_change_for_array_of_3_values(tp9, "TP9")

# Plotting
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(21, 8))
#plt.figure(figsize=(12,8))
ax1.plot(data_sizes, fk_tp2, marker='o', label='II: Fulfilled Object Model')
ax1.plot(data_sizes, fk_tp4, marker='o', label='IV: Activity Existence')
ax1.plot(data_sizes, fk_tp5, marker='o', label='V: Object Existence')
ax1.plot(data_sizes, fk_tp6, marker='o', label='VI: Proper Classes')
ax1.plot(data_sizes, fk_tp7, marker='o', label='VII: AOC Cardinalities (O)')
ax1.plot(data_sizes, fk_tp8, marker='o', label='VIII: AOC Cardinalities (A)')
ax1.plot(data_sizes, fk_tp9, marker='o', label='IX: Behavioral Constraints')

ax1.set_title('Query Scalability for ERS')
ax1.set_xlabel('Dataset Size')
ax1.set_ylabel('Execution Time (s)')
ax1.set_ylim(-5, 155)
ax1.set_xticks(data_sizes)
ax1.grid(False)
#plt.legend()

ax2.plot(data_sizes, ocel_tp2, marker='o', label='II: Fulfilled Object Model')
ax2.plot(data_sizes, ocel_tp4, marker='o', label='IV: Activity Existence')
ax2.plot(data_sizes, ocel_tp5, marker='o', label='V: Object Existence')
ax2.plot(data_sizes, ocel_tp6, marker='o', label='VI: Proper Classes')
ax2.plot(data_sizes, ocel_tp7, marker='o', label='VII: AOC Cardinalities (O)')
ax2.plot(data_sizes, ocel_tp8, marker='o', label='VIII: AOC Cardinalities (A)')
ax2.plot(data_sizes, ocel_tp9, marker='o', label='IX: Behavioral Constraints')

ax2.set_title('Query Scalability for OCEL')
ax2.set_xlabel('Dataset Size')
ax2.set_ylabel('Execution Time (s)')
ax2.set_ylim(-5, 155)
ax2.set_xticks(data_sizes)
ax2.grid(False)

# Shared legend below both plots
handles, labels = ax1.get_legend_handles_labels()
#handles2, labels2 = ax2.get_legend_handles_labels()
fig.legend(handles, labels, loc='lower center', ncol=4, bbox_to_anchor=(0.5, 0))

plt.tight_layout()
plt.subplots_adjust(bottom=0.32)

# TODO: uncomment show
#plt.show()
plt.savefig('query_scalability_ers_ocel.pdf', dpi=300, format='pdf')

# Schema Comparison

# Data sets
# size = '600 MB'
# type_problems = ['TP2', 'TP4', 'TP5', 'TP6', 'TP7', 'TP8', 'TP9']
# ocel_small_size = [13.482402333333333, 0.03411933333333333, 0.8018733333333333, 2.153862333333333, 7.500530666666666,
#                    5.495272, 19.93757066666667]
# partially_fk_small_size = [0.3580096666666667, 0.03890166666666667, 0.8941463333333334, 2.852748666666667,
#                            5.436631666666667, 3.9427376666666665, 21.87860933333334]
# fully_fk_based_small_size = [0.265472, 0.02831966666666667, 0.06692033333333333, 0.06621133333333333, 1.290086,
#                              1.6551573333333334, 7.793634]
#
# ocel_middle_size = [50.27687900000001, 0.05042533333333334, 2.223886333333333, 9.165582333333335, 18.130128000000003,
#                     14.016018333333333, 69.395689]
# partially_fk_middle_size = [0.7910863333333332, 0.05761633333333333, 2.6971556666666667, 8.086228666666667, 17.829787,
#                             12.840667666666667, 108.99213333333334]
# fully_fk_based_middle_size = [0.8425339999999998, 0.032585, 0.10908000000000001, 0.06491533333333332, 4.233168666666667,
#                               12.274294333333332, 25.201540999999995]
#
# ocel_large_size = [93.23574200000002, 0.09744766666666667, 5.018041666666666, 18.95921, 36.583717,
#                    28.497938, 147.72119199999997]
# partially_fk_large_size = [3.3891683333333327, 0.17231933333333335, 7.090934999999999, 19.772227333333333, 40.469602,
#                            23.349789333333334, 135.07528233333338]
# fully_fk_based_large_size = [3.179167, 0.03658366666666667, 0.07045566666666668, 0.08487166666666666, 8.704563666666667,
#                              35.16627666666667, 59.76581466666667]
#
# x = np.arange(len(type_problems))
# width = 0.25
#
# plt.figure(figsize=(12, 6))
# plt.bar(x - width, ocel_large_size, width, label='Relational OCEL 2.0 Schema')
# plt.bar(x, partially_fk_large_size, width, label='Partially Foreign Key-Centric Schema')
# plt.bar(x, fully_fk_based_large_size, width, label='Fully Foreign Key-Centric Schema')
# # plt.bar(x + width, schema_c, width, label='Partially Foreign Key-Centric Schema')
#
# plt.xlabel('Type Problem')
# plt.ylabel('Execution Time (Seconds.Microseconds)')
# plt.title('Query Performance Comparison at ' + size + ' GB')
# plt.xticks(x, type_problems)
# plt.legend()
# plt.grid(axis='y', linestyle='--', alpha=0.7)
# plt.tight_layout()

# TODO: uncomment show
# plt.show()
# TODO: check if statistical analysis is meaningful
# shapiro_ocel_small = shapiro(ocel_small_size)
# shapiro_partially_small = shapiro(partially_fk_small_size)
# shapiro_fully_small = shapiro(fully_fk_based_small_size)
#
# # Display the results
# results = pd.DataFrame({
#     "Schema 0.1 GB": ["Relational OCEL 2.0 Schema", "Partially Foreign Key-Centric Schema",
#                       "Fully Foreign Key-Centric Schema"],
#     "p-value": [shapiro_ocel_small.pvalue, shapiro_partially_small.pvalue, shapiro_fully_small.pvalue]
# })
#
# print(results)
#
# shapiro_ocel_middle = shapiro(ocel_middle_size)
# shapiro_partially_middle = shapiro(partially_fk_middle_size)
# shapiro_fully_middle = shapiro(fully_fk_based_middle_size)
#
# # Display the results
# results = pd.DataFrame({
#     "Schema 0.3 GB": ["Relational OCEL 2.0 Schema", "Partially Foreign Key-Centric Schema",
#                       "Fully Foreign Key-Centric Schema"],
#     "p-value": [shapiro_ocel_middle.pvalue, shapiro_partially_middle.pvalue, shapiro_fully_middle.pvalue]
# })
#
# print(results)
#
# shapiro_ocel_large = shapiro(ocel_large_size)
# shapiro_partially_large = shapiro(partially_fk_large_size)
# shapiro_fully_large = shapiro(fully_fk_based_large_size)
#
# # Display the results
# results = pd.DataFrame({
#     "Schema 0.6GB": ["Relational OCEL 2.0 Schema", "Partially Foreign Key-Centric Schema",
#                      "Fully Foreign Key-Centric Schema"],
#     "p-value": [shapiro_ocel_large.pvalue, shapiro_partially_large.pvalue, shapiro_fully_large.pvalue]
# })
# print(results)
#
# print("H0: There is no statistically significant difference between the proposed schemas")
#
# print("--------------- Friedman Test for 0.1 GB --------------- ")
#
# statistic, p_value = friedmanchisquare(ocel_small_size, partially_fk_small_size, fully_fk_based_small_size)
#
# print("p-value:", p_value)
#
# if p_value < 0.05:
#     print("Significant differences")
# else:
#     print("NO significant difference")
#
# print("--------------- Friedman Test for 0.3 GB --------------- ")
#
# statistic, p_value = friedmanchisquare(ocel_middle_size, partially_fk_middle_size, fully_fk_based_middle_size)
#
# print("p-value:", p_value)
#
# if p_value < 0.05:
#     print("Significant differences")
# else:
#     print("NO significant difference")
#
# print("--------------- Friedman Test for 0.6 GB --------------- ")
#
# statistic, p_value = friedmanchisquare(ocel_large_size, partially_fk_large_size, fully_fk_based_large_size)
#
# print("p-value:", p_value)
#
# if p_value < 0.05:
#     print("Significant differences")
# else:
#     print("NO significant difference")


# other insights
# print("ocel_small_size: " + str(sum(ocel_small_size)))
# print("partially_fk_small_size: " + str(sum(partially_fk_small_size)))
# print("fully_fk_based_small_size: " + str(sum(fully_fk_based_small_size)))
#
# print("ocel_middle_size: " + str(sum(ocel_middle_size)))
# print("partially_fk_middle_size: " + str(sum(partially_fk_middle_size)))
# print("fully_fk_based_middle_size: " + str(sum(fully_fk_based_middle_size)))
#
# print("ocel_large_size: " + str(sum(ocel_large_size)))
# print("partially_fk_large_size: " + str(sum(partially_fk_large_size)))
# print("fully_fk_based_large_size: " + str(sum(fully_fk_based_large_size)))
