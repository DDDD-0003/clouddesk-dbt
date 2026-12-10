-- Staging model for fp_orders. Grain: one row per order line, same as the source.
-- Cleans casing, renames columns and casts types. No joins or business logic here.
-- Descriptive columns (customer_name, customer_city, restaurant_name, ...) are left out
-- on purpose: the dimensions take them from the master tables, which avoids the
-- customer 5 "Round Rock" copy found in Milestone 1.

with source as (

    select * from {{ source('metroeats', 'fp_orders') }}

),

renamed as (

    select
        -- ids
        cast(order_id as int64)        as order_id,
        cast(customer_id as int64)     as customer_id,
        cast(restaurant_id as int64)   as restaurant_id,
        cast(driver_id as int64)       as driver_id,
        cast(item_id as int64)         as item_id,

        -- time
        cast(order_datetime as timestamp)   as ordered_at,
        date(order_datetime)                as order_date,

        -- line values
        cast(unit_price as numeric)    as unit_price,
        cast(quantity as int64)        as quantity,
        cast(discount as numeric)      as discount_amount,   -- NULL kept; marts decide how to treat it

        -- order values (repeated on every line in the source)
        cast(tip as numeric)           as tip_amount,        -- NULL kept: no recorded tip

        -- standardize the five casing variants into one spelling each
        initcap(lower(trim(order_status)))  as order_status,  -- Delivered, Cancelled
        case lower(trim(payment_method))
            when 'card'      then 'Card'
            when 'paypal'    then 'PayPal'
            when 'apple_pay' then 'Apple Pay'
        end                                  as payment_method

    from source

)

select * from renamed