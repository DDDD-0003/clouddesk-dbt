-- Staging model for fp_restaurants. Grain: one row per restaurant.
-- Rows 41 and 42 are kept here; staging only cleans. The snapshot removes them.

with source as (

    select * from {{ source('metroeats', 'fp_restaurants') }}

),

renamed as (

    select
        cast(restaurant_id as int64)              as restaurant_id,
        trim(restaurant_name)                     as restaurant_name,   -- removes the trailing space on row 41
        initcap(trim(cuisine))                    as cuisine,           -- "sushi" becomes "Sushi"
        lpad(cast(zip as string), 5, '0')         as zip,
        trim(city)                                as city,
        upper(trim(state))                        as state,
        cast(commission_rate as numeric)          as commission_rate,
        cast(is_active as int64) = 1              as is_active          -- 0/1 becomes FALSE/TRUE

    from source

)

select * from renamed