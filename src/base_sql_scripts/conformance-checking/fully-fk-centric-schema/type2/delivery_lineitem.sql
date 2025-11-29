SELECT
  clock_timestamp();

-- Next queries ensure the "at least" 1 relation
SELECT
  li_lineitemkey
FROM
  lineitem li
WHERE
  li.d_deliverykey IS NULL;

SELECT
  d.d_deliverykey
FROM
  delivery d
  LEFT JOIN lineitem li ON d.d_deliverykey = li.d_deliverykey
WHERE
  d.d_deliverykey IS NULL;

SELECT
  clock_timestamp();