import matplotlib
import pandas as pd
import psycopg2
import matplotlib.pyplot as plt
import seaborn as sns
from PIL.ImageOps import scale

# Set font size
SMALL_SIZE = 24
MEDIUM_SIZE = 26
BIGGER_SIZE = 26

plt.rc('font', size=SMALL_SIZE)  # controls default text sizes
plt.rc('axes', titlesize=SMALL_SIZE)  # fontsize of the axes title
plt.rc('axes', labelsize=SMALL_SIZE)  # fontsize of the x and y labels
plt.rc('xtick', labelsize=SMALL_SIZE)  # fontsize of the tick labels
plt.rc('ytick', labelsize=SMALL_SIZE)  # fontsize of the tick labels
plt.rc('legend', fontsize=SMALL_SIZE)  # legend fontsize
plt.rc('figure', titlesize=BIGGER_SIZE)  # fontsize of the figure title

matplotlib.rcParams['pdf.fonttype'] = 42
matplotlib.rcParams['ps.fonttype'] = 42

def get_exp_results(exp_ids:list, cursor):
    sql_list = f'(\'{exp_ids[0]}\''
    for exp_id in exp_ids[1:]:
        sql_list += ', \'' + exp_id + '\''
    sql_list += ')'

    query = f'''
               SELECT s.*, r.*
               FROM experiments.setup s
                        JOIN experiments.results r ON s.experiment_id = r.experiment_id
               WHERE s.exp_group IN {sql_list};'''

    #print(query)

    cursor.execute(query)
    rows = cursor.fetchall()
    columns = [desc[0] for desc in cursor.description]
    df = pd.DataFrame(rows, columns=columns)
    return df

def plot_batch_time_diffs():
    # Retrieve the table as a DataFrame
    try:
        conn = psycopg2.connect(
            host="localhost",
            port=5433,
            dbname="ocbc",
            user="root",
            password="1234")

        with conn.cursor() as cursor:
            cursor.execute(
                """SET search_path TO experiments;"""
            )


            # df_types_statement_triggers = get_exp_results(['13','16','19'], cursor)
            # create_time_plot_for_types(df_types_statement_triggers, dirty=True, schema='OCEL',
            #                            constraint_type='statement_triggers')
            # create_time_plot_for_types(df_types_statement_triggers, dirty=False, schema='OCEL',
            #                            constraint_type='statement_triggers')
            #
            # df_types_functions = get_exp_results(['12','15','18'], cursor)
            # create_time_plot_for_types(df_types_functions, dirty=True, schema='OCEL',
            #                            constraint_type='functions')
            # create_time_plot_for_types(df_types_functions, dirty=False, schema='OCEL',
            #                            constraint_type='functions')

            #df_types_def_triggers = get_exp_results(['3'], cursor)
            #create_time_plot_for_types(df_types_def_triggers, dirty=True, schema='OCEL', constraint_type='deferrable_triggers')
            #create_time_plot_for_types(df_types_def_triggers, dirty=False, schema='OCEL',
            #                           constraint_type='deferrable_triggers')

            df_diff_constraints = get_exp_results(['11', '14', '17'], cursor)
            create_time_plot(df_diff_constraints, dirty=True, batch_sizes=[500,1000,1500], schema='OCEL')
            create_time_plot(df_diff_constraints, dirty=False, batch_sizes=[500,1000,1500], schema='OCEL')

            # df_types_statement_triggers = get_exp_results(['22','25','28'], cursor)
            # create_time_plot_for_types(df_types_statement_triggers, dirty=True, schema='FK',
            #                            constraint_type='statement_triggers')
            # create_time_plot_for_types(df_types_statement_triggers, dirty=False, schema='FK',
            #                            constraint_type='statement_triggers')

            # df_types_functions = get_exp_results(['21','24','27'], cursor)
            # create_time_plot_for_types(df_types_functions, dirty=True, schema='FK',
            #                            constraint_type='functions')
            # create_time_plot_for_types(df_types_functions, dirty=False, schema='FK',
            #                            constraint_type='functions')

            # df_types_def_triggers = get_exp_results(['8'], cursor)
            # create_time_plot_for_types(df_types_def_triggers, dirty=True, schema='FK',
            #                            constraint_type='deferrable_triggers')
            # create_time_plot_for_types(df_types_def_triggers, dirty=False, schema='FK',
            #                            constraint_type='deferrable_triggers')

            df_types_statement_triggers = get_exp_results(['13','16','19', '22', '25', '28'], cursor)
            create_time_plot_for_types_grid(df_types_statement_triggers, dirty=True, constraint_type='statement_triggers')
            df_types_statement_triggers = get_exp_results(['21','24','27', '12','15','18'], cursor)
            create_time_plot_for_types_grid(df_types_statement_triggers, dirty=True,
                                            constraint_type='functions')

            df_types_statement_triggers = get_exp_results(['13', '16', '19', '22', '25', '28'], cursor)
            create_time_plot_for_types_grid(df_types_statement_triggers, dirty=False,
                                            constraint_type='statement_triggers')
            df_types_statement_triggers = get_exp_results(['21', '24', '27', '12', '15', '18'], cursor)
            create_time_plot_for_types_grid(df_types_statement_triggers, dirty=False,
                                            constraint_type='functions')

            df_diff_constraints = get_exp_results(['20', '23', '26','11', '14', '17'], cursor)
            create_time_plot_grid(df_diff_constraints, dirty=True, batch_sizes=[500,1000,1500])
            create_time_plot_grid(df_diff_constraints, dirty=False, batch_sizes=[500, 1000, 1500])

    except Exception as e:
        print(f'Error occured during plotting: {e}')

def create_time_plot_for_types(df, dirty, schema, constraint_type):
    const2desc = {
        'statement_triggers': 'Statement Triggers',
        'deferrable_triggers': 'Deferrable Triggers',
        'functions': 'Constraint Queries',
        'none': 'No Constraints'
    }

    type2desc = {
        'type01': 'I: Valid Object Model',
        'type03': 'III: Monotonicity',
        'type06': 'VI: Types of E2O Relations',
        'type07': 'VII: AOC Cardinalities (Objects)',
        'type08': 'VIII: AOC Cardinalities (Events)',
        'type09': 'IX: Behavioral Constraints'
    }

    df = df[
        (df['oced_schema'] == schema) & (df['dirty'] == dirty)].copy()
    df = df.sort_values(['active_constraints', 'batch_timestamp'])
    #df["settings"] = df["constraint_type"].apply(lambda x: const2desc[x])
    df["settings"] = df["active_constraints"].apply(lambda x: type2desc[x])

    plt.figure(figsize=(12, 8))
    sns.lineplot(data=df, x="events_inserted", y="time_measured", hue="settings", marker='o')
    plt.xlabel('Events Inserted')
    plt.ylabel('Time (s)')
    dirty_suffix = 'Noisy' if dirty else 'Clean'
    #plt.title(
    #    f'Time for Event Insertion for Different Constraint Types \n ({dirty_suffix} Log, Batch Size: 1000, Constraint Impl.: {const2desc[constraint_type]})')
    plt.legend()
    plt.tight_layout()
    plt.savefig(f'plots/time_vs_events_inserted_types_{dirty_suffix}_{schema}_{constraint_type}.pdf', dpi=300, format='pdf')

    #df = df[
    #    (df['oced_schema'] == schema) & (df['dirty'] == dirty)].copy()
    #df = df.sort_values(['active_constraints', 'batch_timestamp'])
    # df["settings"] = df["constraint_type"].apply(lambda x: const2desc[x])
    #df["settings"] = df["active_constraints"].apply(lambda x: type2desc[x])

    plt.figure(figsize=(12, 8))
    sns.lineplot(data=df, x="events_inserted", y="time_for_insertion", hue="settings", marker='o')
    plt.xlabel('Events Inserted')
    plt.ylabel('Time per Batch Insertion (s)')
    dirty_suffix = 'Noisy' if dirty else 'Clean'
    plt.ylim(-5, 150)
    #plt.title(
    #    f'Time for Event Insertion for Different Constraint Types \n ({dirty_suffix} Log, Batch Size: 1000, Constraint Impl.: {const2desc[constraint_type]})')
    plt.legend()
    plt.tight_layout()
    plt.savefig(f'plots/time_vs_events_inserted_types_{dirty_suffix}_{schema}_{constraint_type}_insertion_time.pdf',
                dpi=300, format='pdf')

def create_time_plot_for_types_grid(df, dirty, constraint_type):
    const2desc = {
        'statement_triggers': 'Statement Triggers',
        'deferrable_triggers': 'Deferrable Triggers',
        'functions': 'Constraint Queries',
        'none': 'No Constraints'
    }

    type2desc = {
        'type01': 'I: Valid Object Model',
        'type03': 'III: Monotonicity',
        'type06': 'VI: Types of E2O Relations',
        'type07': 'VII: AOC Cardinalities (O)',
        'type08': 'VIII: AOC Cardinalities (A)',
        'type09': 'IX: Behavioral Constraints'
    }

    schema_names = {
        'OCEL': 'OCEL Schema',
        'FK': 'ERS Schema'
    }
    dirty_suffix = 'Noisy' if dirty else 'Clean'

    df = df[(df['dirty'] == dirty)].copy()
    df = df.sort_values(['active_constraints', 'batch_timestamp'])
    #df["settings"] = df["constraint_type"].apply(lambda x: const2desc[x])
    df["settings"] = df["active_constraints"].apply(lambda x: type2desc[x])
    df["schema_display"] = df["oced_schema"].map(schema_names)  # Create display column

    g = sns.FacetGrid(df, col="schema_display", hue="settings", height=8.5, aspect=0.75)
    g.map(sns.lineplot, "events_inserted", "time_for_insertion", marker='o')
    g.set_titles("{col_name}")
    g.add_legend(
        title='Active Checks',
        ncol=2,  # Number of columns
        frameon=True,  # Show frame
        fancybox=True,  # Rounded corners
        shadow=False,
        loc='upper center',
        fontsize=22,
        title_fontsize=22,
        bbox_to_anchor=(0.77, 0.9)
    )
    #legend = g._legend
    #legend.set_bbox_to_anchor((0.5, 0))  # Position below plots, centered
    #legend.set_loc('upper right')
    g.set_axis_labels("Events Inserted", "Time per Batch Insertion (s)")
    plt.tight_layout()
    plt.savefig(f'plots/combined_time_vs_events_inserted_types_{dirty_suffix}_{constraint_type}_insertion_time.pdf', dpi=300, format='pdf')

def create_time_plot_grid(df, dirty, batch_sizes):
    const2desc = {
        'statement_triggers': 'Statement Triggers',
        'deferrable_triggers': 'Deferrable Triggers',
        'functions': 'Constraint Queries',
        'none': 'No Constraints'
    }

    schema_names = {
        'OCEL': 'OCEL Schema',
        'FK': 'ERS Schema'
    }
    dirty_suffix = 'Noisy' if dirty else 'Clean'

    df = df[
        (df['dirty'] == dirty) & (df['batch_size'].isin(batch_sizes))].copy()
    df["settings"] = df["constraint_type"].apply(lambda x: const2desc[x]) + "; " + df["batch_size"].astype(str)

    #df = df.sort_values(['active_constraints', 'batch_timestamp'])
    #df["settings"] = df["constraint_type"].apply(lambda x: const2desc[x])
    #df["settings"] = df["active_constraints"].apply(lambda x: type2desc[x])
    df["schema_display"] = df["oced_schema"].map(schema_names)  # Create display column

    g = sns.FacetGrid(df, col="schema_display", hue="settings", height=8.5, aspect=0.75)
    g.map(sns.lineplot, "events_inserted", "time_for_insertion", marker='o')
    g.set_titles("{col_name}")
    g.yscale('log')
    g.add_legend(
        title='Implementation',
        ncol=2,  # Number of columns
        frameon=True,  # Show frame
        fancybox=True,  # Rounded corners
        shadow=False,
        loc='upper center',
        fontsize=22,
        title_fontsize=22,
        bbox_to_anchor=(0.77, 0.9)
    )

    g.set_axis_labels("Events Inserted", "Time per Batch Insertion (s)")
    plt.tight_layout()
    plt.savefig(f'plots/combined_time_vs_events_inserted_types_{dirty_suffix}_insertion_time.pdf', dpi=300, format='pdf')

def create_time_plot(df, dirty, batch_sizes, schema):
    const2desc = {
        'statement_triggers': 'Statement Triggers',
        'deferrable_triggers': 'Deferrable Triggers',
        'functions': 'Constraint Queries',
        'none': 'No Constraints'
    }

    df = df[
        (df['oced_schema'] == schema) & (df['dirty'] == dirty) & (df['batch_size'].isin(batch_sizes))].copy()
    df["settings"] = df["constraint_type"].apply(lambda x: const2desc[x]) + "; " + df["batch_size"].astype(str)

    plt.figure(figsize=(12, 8))
    sns.lineplot(data=df, x="events_inserted", y="time_measured", hue="settings", marker='o', estimator="mean", errorbar=("ci", 95))
    plt.xlabel('Events Inserted')
    plt.ylabel('Time (s)')
    plt.ylim(bottom=-5)
    dirty_suffix = 'Noisy' if dirty else 'Clean'
    #plt.title(
    #    f'Time for Event Insertion for Different Constraint Implementations \n ({dirty_suffix} Log, Batch Sizes: [{", ".join(map(str, batch_sizes))}])')
    plt.legend()
    plt.tight_layout()
    plt.savefig(f'plots/time_vs_events_inserted_{dirty_suffix}_{schema}.pdf', dpi=300, format='pdf')

    plt.figure(figsize=(12, 8))
    sns.lineplot(data=df, x="events_inserted", y="time_for_insertion", hue="settings", marker='o', estimator="mean",
                 errorbar=("ci", 95))
    plt.xlabel('Events Inserted')
    plt.ylabel('Time per Batch Insertion (s)')
    plt.ylim(-5, 150)
    dirty_suffix = 'Noisy' if dirty else 'Clean'
    #plt.title(
    #    f'Time for Event Insertion for Different Constraint Implementations \n ({dirty_suffix} Log, Batch Sizes: [{", ".join(map(str, batch_sizes))}])')
    plt.legend()
    plt.tight_layout()
    plt.savefig(f'plots/time_vs_events_inserted_{dirty_suffix}_{schema}_insertion_time.pdf', dpi=300, format='pdf')


def main():
    try:
        conn = psycopg2.connect(
            host="localhost",
            port=5433,
            dbname="ocbc",
            user="root",
            password="1234"
        )

        plot_batch_time_diffs()
    except Exception as e:
        print(f'Error occured during connection: {e}')


if __name__ == '__main__':
    main()
