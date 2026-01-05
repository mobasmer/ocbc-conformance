# OCBC Conformance Checking

1. Start db using

(with password)
```bash
docker run --name master-thesis-db --shm-size=512m -e POSTGRES_USER=root -e POSTGRES_PASSWORD=1234 -e POSTGRES_DB=ocbc -p 5432:5432 -d postgres
```

OR (without password)
```bash
docker run --name master-thesis-db --shm-size=512m \
    -e POSTGRES_USER=root \
    -e POSTGRES_HOST_AUTH_METHOD=trust \
    -e POSTGRES_DB=ocbc \
    -p 5432:5432 \
    -d postgres
```

2. Set environment varaibles

PROJECT_ROOT - represents the root of the project. Therefore this needs to be customized.

See detailed documentation at: [gregrahn/tpch-kit](https://github.com/gregrahn/tpch-kit):

```bash
export PROJECT_ROOT=/Users/radufalcusan/Documents/uni/master/tpc-h
export DSS_CONFIG=$PROJECT_ROOT/tpch-kit/dbgen
export DSS_QUERY=$DSS_CONFIG/queries
export DSS_PATH=/Users/radufalcusan/Documents/uni/master/tpc-h/output
export SCHEMA_NAME="ocel_100mb"

export POSTGRES_USER=root
export POSTGRES_PASSWORD=1234
export POSTGRES_DB=ocbc
export POSTGRES_PORT=5432
```

Generate 1 GB:
Navigate into ./tpch-kit/dbgen dir and execute (for 1 GB): 

```bash
./dbgen -v -s 1
```

3. Execute the following command only if an error occurred during a previous attempt.
```bash
psql -U $POSTGRES_USER -d $POSTGRES_DB -f $PROJECT_ROOT/tpch-kit/dbgen
```

4. Execute script from scripts/sql/tpc-h-create-tables.sql in the postgresql container

Set the schema at the beginning of the script as in the following example (for OCEL 2.0 - 100MB):

```sql
CREATE SCHEMA IF NOT EXISTS ocel_100mb;
SET search_path TO ocel_100mb;
DROP EXTENSION IF EXISTS "uuid-ossp";
CREATE EXTENSION "uuid-ossp" SCHEMA ocel_100mb;
```

5. Execute from terminal after paths are adjusted (following script populates the tables):

```bash

export PGOPTIONS="-c search_path=${SCHEMA_NAME}"

for table in customer nation region supplier part partsupp orders lineitem; do
    echo "Loading $table into $SCHEMA_NAME..."
    
    sed 's/|$//' "$DSS_PATH/$table.tbl" > "/tmp/$table.tbl"

    psql -h 127.0.0.1 -p "$POSTGRES_PORT" -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
         -c "\copy $table FROM '/tmp/$table.tbl' CSV DELIMITER '|'"
done

```

6. Execute script from scripts/sql/update-tpc-h.sql in the postgresql container.
Note: the execution of this script is not required for the fully fk-centric schema.

Set the schema at the beginning of the script as in the following example (for OCEL 2.0 - 100MB):

```sql
CREATE SCHEMA IF NOT EXISTS ocel_100mb;
SET search_path TO ocel_100mb;
DROP EXTENSION IF EXISTS "uuid-ossp";
CREATE EXTENSION "uuid-ossp" SCHEMA ocel_100mb;
```

7. Execute the script from scripts/sql/relational-ocel-2.0-schema.sql OR  scripts/sql/partially-fk-key-centric-schema.sql OR scripts/sql/fully-fk-centric-schema.sql in the postgresql container, depending on the schema that you want.

Set the schema at the beginning of the script as in the following example (for OCEL 2.0 - 100MB):

```sql
CREATE SCHEMA IF NOT EXISTS ocel_100mb;
SET search_path TO ocel_100mb;
DROP EXTENSION IF EXISTS "uuid-ossp";
CREATE EXTENSION "uuid-ossp" SCHEMA ocel_100mb;
```

## Acknowledgments

Data generation was done using the [gregrahn/tpch-kit](https://github.com/gregrahn/tpch-kit) repository.  
Used for academic purposes only.
