drop schema if exists experiments CASCADE;
create schema experiments;
SET search_path TO experiments;

-- can always look for latest experiment for given setup via id.
drop table if exists setup;
create table setup (
    experiment_id serial primary key,
    batch_size integer,
    selection_limit integer,
    active_constraints text CHECK (active_constraints IN ('none', 'type01', 'type03', 'type06', 'type07', 'type08', 'type09', 'all')),
    constraint_type text CHECK (constraint_type IN ('none', 'deferrable_triggers',
                                                  'functions', 'statement_triggers')),
    dirty boolean,
    insert_mode text CHECK (insert_mode IN ('single', 'bulk')),
    insert_selection text CHECK (insert_selection IN ('events', 'orders-batching-events', 'orders-batching-orders')),
    -- insert first (in time) n events, fetch events based on selected orders then batch events by time,
    -- fetch events based on orders then batch events by orders
    oced_schema text CHECK(oced_schema IN ('OCEL', 'FK')),
    setup_time timestamp DEFAULT CURRENT_TIMESTAMP,
    exp_group VARCHAR DEFAULT NULL
);

drop table if exists results;
create table results (
    experiment_id integer REFERENCES setup,
    batch_timestamp timestamp,
    time_measured int,
    events_inserted integer,
    batch_no integer,
    PRIMARY KEY (experiment_id, batch_no)
);


drop table if exists violation_log;
CREATE TABLE IF NOT EXISTS violation_log (
    id SERIAL PRIMARY KEY,
    log_time TIMESTAMPTZ DEFAULT now(),
    message TEXT
);

alter table experiments.setup
    add column valid_run BOOLEAN DEFAULT FALSE,
    add column valid_exp BOOLEAN DEFAULT FALSE;