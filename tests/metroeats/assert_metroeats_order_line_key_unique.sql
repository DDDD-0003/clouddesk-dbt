-- The fact table's key is order_id + line_number.
-- order_id + item_id isn't unique: 23 orders list the same item twice (Milestone 1).
-- If line_number were assigned wrong, two lines would share a key, and any join
-- back to the order lines would duplicate rows and inflate net_revenue.
-- Returns rows that break the rule; the test passes when it returns none.

select
    order_id,
    line_number,
    count(*) as copies

from {{ ref('fct_order_lines') }}
group by order_id, line_number
having count(*) > 1