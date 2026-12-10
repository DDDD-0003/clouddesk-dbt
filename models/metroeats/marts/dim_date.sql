-- Date dimension. One row per calendar day, covering the full range of order dates.

with bounds as (

    select
        min(order_date) as first_date,
        max(order_date) as last_date

    from {{ ref('int_metroeats__orders') }}

),

days as (

    select full_date
    from bounds,
    unnest(generate_date_array(first_date, last_date)) as full_date

)

select
    cast(format_date('%Y%m%d', full_date) as int64)   as date_key,   -- e.g. 20240115
    full_date,
    extract(year from full_date)                       as year,
    extract(quarter from full_date)                    as quarter,
    extract(month from full_date)                      as month,
    extract(day from full_date)                        as day,
    format_date('%A', full_date)                       as weekday,
    extract(dayofweek from full_date) in (1, 7)        as is_weekend   -- Sunday = 1, Saturday = 7

from days