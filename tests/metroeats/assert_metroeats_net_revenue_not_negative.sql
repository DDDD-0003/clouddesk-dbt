-- Net revenue = unit_price * quantity - discount_amount, and should never be negative.
-- Discounts are fixed amounts ($1 to $3), and the cheapest item is $3.50,
-- so a negative value would mean a discount was applied twice or to the wrong line.
-- Returns rows that break the rule; the test passes when it returns none.

select
    order_id,
    line_number,
    unit_price,
    quantity,
    discount_amount,
    net_revenue

from {{ ref('fct_order_lines') }}
where net_revenue < 0