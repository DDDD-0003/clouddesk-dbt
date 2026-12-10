-- Staging model for fp_customers. Grain: one row per customer.

with source as (

    select * from {{ source('metroeats', 'fp_customers') }}

),

renamed as (

    select
        cast(customer_id as int64)                          as customer_id,
        concat(trim(first_name), ' ', trim(last_name))      as customer_name,
        lower(trim(email))                                   as email,          -- NULL kept: 10% missing
        trim(phone)                                          as phone,          -- NULL kept: 20.5% missing
        lpad(cast(zip as string), 5, '0')                    as zip,            -- restores leading zeros (02108)
        trim(city)                                           as city,
        upper(trim(state))                                   as state,
        initcap(trim(loyalty_tier))                          as loyalty_tier,   -- Bronze, Silver, Gold
        cast(signup_date as date)                            as signup_date

    from source

)

select * from renamed