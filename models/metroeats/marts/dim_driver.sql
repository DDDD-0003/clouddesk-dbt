-- Driver dimension. One row per driver.

with drivers as (

    select * from {{ ref('stg_metroeats__drivers') }}

)

select
    farm_fingerprint(cast(driver_id as string))   as driver_key,   -- surrogate key
    driver_id,                                                     -- natural key
    driver_name,
    vehicle_type,
    region,
    hire_date,
    status

from drivers