SELECT
  clock_timestamp();

-- Verify that every lineitem has an order as reference
SELECT
  l.li_lineitemkey
FROM
  lineitem l
WHERE
  l.l_orderkey IS NULL;

-- Verify that there are no orders, which are not having a reference to lineitems
SELECT
  o.o_orderkey
FROM
  orders o
  LEFT JOIN lineitem l ON o.o_orderkey = l.l_orderkey
WHERE
  l.l_orderkey IS NULL;

SELECT
  clock_timestamp();