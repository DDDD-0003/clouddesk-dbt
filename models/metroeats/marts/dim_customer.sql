-- Customer dimension. One row per customer. All attributes are Type 1 or Type 0.
-- City and state come from the customer master, so the "Round Rock" copy
-- in fp_orders never reaches this table.

with customers as (

    select * from {{ ref('stg_metroeats__customers') }}

)

select
    farm_fingerprint(cast(customer_id as string))   as customer_key,   -- surrogate key
    customer_id,                                                       -- natural key
    customer_name,
    email,
    zip,
    city,
    state,
    loyalty_tier,
    signup_date

from customers