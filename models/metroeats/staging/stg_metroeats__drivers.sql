-- Staging model for fp_drivers. Grain: one row per driver.

with source as (

    select * from {{ source('metroeats', 'fp_drivers') }}

),

renamed as (

    select
        cast(driver_id as int64)           as driver_id,
        trim(driver_name)                  as driver_name,
        initcap(trim(vehicle_type))        as vehicle_type,
        initcap(trim(region))              as region,
        cast(hire_date as date)            as hire_date,
        initcap(trim(status))              as status          -- Active, Inactive

    from source

)

select * from renamed