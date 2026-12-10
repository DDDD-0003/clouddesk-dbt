-- Order line fact. Grain: one row per item line in an order (order_id + line_number).
-- restaurant_key points to the restaurant version valid on the order date.

with lines as (

    select * from {{ ref('int_metroeats__order_lines') }}

)

select
    -- degenerate dimensions
    l.order_id,
    l.line_number,

    -- foreign keys
    c.customer_key,
    r.restaurant_key,
    p.product_key,
    d.driver_key,
    dt.date_key,

    -- degenerate dimensions
    l.order_status,
    l.payment_method,

    -- measures
    l.quantity,
    l.unit_price,
    l.discount_amount,
    l.net_revenue,

    -- flags
    l.is_quantity_outlier

from lines as l
join {{ ref('dim_customer') }} as c
    on c.customer_id = l.customer_id
join {{ ref('dim_restaurant') }} as r
    on  r.restaurant_id = l.restaurant_id
    and l.order_date between r.effective_date and r.expiration_date
join {{ ref('dim_product') }} as p
    on p.item_id = l.item_id
join {{ ref('dim_driver') }} as d
    on d.driver_id = l.driver_id
join {{ ref('dim_date') }} as dt
    on dt.full_date = l.order_date