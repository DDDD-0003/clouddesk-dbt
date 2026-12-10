-- One row per order line, with the business rules applied.
-- line_number: (order_id, item_id) isn't unique; 23 orders list the same item twice
--   with different quantities or discounts, so each line gets its own number.
-- is_quantity_outlier: quantity = 99 is flagged, not deleted (Milestone 1 decision).
-- discount_amount: NULL is treated as 0, so only recorded discounts reduce revenue.

with order_lines as (

    select * from {{ ref('stg_metroeats__orders') }}

),

numbered as (

    select
        order_id,
        row_number() over (
            partition by order_id
            order by item_id, unit_price, quantity
        )                                         as line_number,
        customer_id,
        restaurant_id,
        driver_id,
        item_id,
        ordered_at,
        order_date,
        order_status,
        payment_method,
        tip_amount,
        unit_price,
        quantity,
        coalesce(discount_amount, 0)              as discount_amount,
        unit_price * quantity                     as gross_revenue,
        unit_price * quantity
            - coalesce(discount_amount, 0)        as net_revenue,
        quantity = 99                             as is_quantity_outlier

    from order_lines

)

select * from numbered