SELECT
  clock_timestamp();

-- Next queries ensure the "at least" 1 relation
SELECT
  o.o_orderkey
FROM
  orders o
WHERE
  o.o_custkey IS NULL;

SELECT
  clock_timestamp();