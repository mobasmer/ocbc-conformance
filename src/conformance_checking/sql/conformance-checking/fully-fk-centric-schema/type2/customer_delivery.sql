SELECT
  clock_timestamp();

-- Next queries ensure the "at least" 1 relation
SELECT
  d.d_deliverykey
FROM
  delivery d
WHERE
  d.c_custkey IS NULL;

SELECT
  clock_timestamp();