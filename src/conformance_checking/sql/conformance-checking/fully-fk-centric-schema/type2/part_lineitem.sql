SELECT
  clock_timestamp();

-- Next queries ensure the "at least" 1 relation
SELECT
  l.li_lineitemkey
FROM
  lineitem l
WHERE
  l.l_partkey IS NULL;

SELECT
  p.p_partkey
FROM
  part p
  LEFT JOIN lineitem l ON l.l_partkey = p.p_partkey
WHERE
  l.l_partkey IS NULL;

SELECT
  clock_timestamp();