-- Restaurant dimension, built from the Type 2 snapshot. One row per restaurant version.
-- The snapshot started on its first run date, but orders go back to 2024.
-- Each restaurant's first version gets an effective_date of 1900-01-01, so older
-- orders still find a match. Later versions use the real change date.

with snapshot as (

    select
        *,
        row_number() over (
            partition by restaurant_id
            order by dbt_valid_from
        ) as version_number

    from {{ ref('snap_metroeats__restaurants') }}

)

select
    farm_fingerprint(dbt_scd_id)                      as restaurant_key,   -- surrogate key, one per version
    restaurant_id,                                                         -- natural key
    restaurant_name,
    regexp_replace(restaurant_name, r'\s*#\d+$', '') as brand,            -- "Noodle Bar #3" -> "Noodle Bar"
    cuisine,
    zip,
    city,
    state,
    commission_rate,
    is_active,
    case
        when version_number = 1 then date '1900-01-01'
        else date(dbt_valid_from)
    end                                               as effective_date,
    coalesce(date(dbt_valid_to), date '9999-12-31')   as expiration_date,
    dbt_valid_to is null                              as is_current

from snapshot