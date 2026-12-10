-- Restaurant dimension. One row per restaurant version.
-- Type 2 attributes (commission_rate, is_active) and the validity dates come from the snapshot.
-- Type 1 attributes (name, cuisine, location) come from staging, so a correction
-- like "Bbq" -> "BBQ" shows up on every version, past and current.
-- Each restaurant's first version starts at 1900-01-01, because the snapshot began
-- after the orders were placed.

with snapshot as (

    select
        *,
        row_number() over (
            partition by restaurant_id
            order by dbt_valid_from
        ) as version_number

    from {{ ref('snap_metroeats__restaurants') }}

),

current_attributes as (

    select * from {{ ref('stg_metroeats__restaurants') }}

)

select
    farm_fingerprint(s.dbt_scd_id)                       as restaurant_key,   -- surrogate key, one per version
    s.restaurant_id,                                                          -- natural key

    -- Type 1: always the latest value
    c.restaurant_name,
    regexp_replace(c.restaurant_name, r'\s*#\d+$', '')   as brand,
    c.cuisine,
    c.zip,
    c.city,
    c.state,

    -- Type 2: the value for this version
    s.commission_rate,
    s.is_active,

    case
        when s.version_number = 1 then date '1900-01-01'
        else date(s.dbt_valid_from)
    end                                                  as effective_date,
    coalesce(date(s.dbt_valid_to), date '9999-12-31')    as expiration_date,
    s.dbt_valid_to is null                               as is_current

from snapshot as s
join current_attributes as c
    on c.restaurant_id = s.restaurant_id