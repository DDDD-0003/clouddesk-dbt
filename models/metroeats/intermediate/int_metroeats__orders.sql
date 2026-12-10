-- One row per order. Rolls order lines up to the order level.
-- tip_amount uses MAX because the source copies the same tip onto every line;
-- SUM would count it once per line (Milestone 2, Comparison 3).
-- Order header columns never conflict within an order (checked in Milestone 1),
-- so MAX returns the single value they all share.

with order_lines as (

    select * from {{ ref('int_metroeats__order_lines') }}

),

orders as (

    select
        order_id,
        max(customer_id)              as customer_id,
        max(restaurant_id)            as restaurant_id,
        max(driver_id)                as driver_id,
        max(ordered_at)               as ordered_at,
        max(order_date)               as order_date,
        max(order_status)             as order_status,
        max(payment_method)           as payment_method,
        max(tip_amount)               as tip_amount,          -- NULL stays NULL
        sum(net_revenue)              as order_subtotal,
        count(*)                      as line_count,
        logical_or(is_quantity_outlier) as has_outlier_line

    from order_lines
    group by order_id

)

select * from orders