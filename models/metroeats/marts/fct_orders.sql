-- Order fact. Grain: one row per order (order_id).
-- Holds tip_amount, which is recorded once per order and would double up at line grain.

with orders as (

    select * from {{ ref('int_metroeats__orders') }}

)

select
    -- degenerate dimension
    o.order_id,

    -- foreign keys
    c.customer_key,
    r.restaurant_key,
    d.driver_key,
    dt.date_key,

    -- degenerate dimensions
    o.order_status,
    o.payment_method,

    -- measures
    o.tip_amount,          -- NULL kept: no recorded tip
    o.order_subtotal,
    o.line_count,

    -- flags
    o.has_outlier_line

from orders as o
join {{ ref('dim_customer') }} as c
    on c.customer_id = o.customer_id
join {{ ref('dim_restaurant') }} as r
    on  r.restaurant_id = o.restaurant_id
    and o.order_date between r.effective_date and r.expiration_date
join {{ ref('dim_driver') }} as d
    on d.driver_id = o.driver_id
join {{ ref('dim_date') }} as dt
    on dt.full_date = o.order_date