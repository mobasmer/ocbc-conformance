SELECT
    clock_timestamp();

-- every create order must be followed by at least one (double arrow) pick item
SELECT
    'Response: create order - pick item',
    co.ocel_id,
    co.ocel_time
FROM
    event_createorder co
    JOIN lineitem li ON li.l_orderkey = co.ocel_object_id
    LEFT JOIN event_pickitem pi ON pi.ocel_object_id = li.li_lineitemkey
    AND co.ocel_time < pi.ocel_time
GROUP BY
    co.ocel_id,
    co.ocel_time
HAVING
    COUNT(pi.ocel_id) < 1;

SELECT
    clock_timestamp();