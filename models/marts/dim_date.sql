-- Date dimension covering all account signup and ticket dates.
-- Note: end_date includes current_date(), so the row count changes depending on the run date.
with bounds as (
    select
        least(
            coalesce((select min(signup_date) from {{ ref('stg_accounts') }}), current_date()),
            coalesce((select min(opened_date) from {{ ref('stg_tickets') }}), current_date())
        ) as start_date,
        greatest(
            coalesce((select max(opened_date) from {{ ref('stg_tickets') }}), current_date()),
            coalesce((select max(closed_date) from {{ ref('stg_tickets') }}), current_date()),
            current_date()
        ) as end_date
),

dates as (
    select date_day
    from bounds,
    unnest(generate_date_array(start_date, end_date)) as date_day
)

select
    date_day,
    extract(year from date_day) as year,
    extract(quarter from date_day) as quarter,
    extract(month from date_day) as month,
    format_date('%B', date_day) as month_name,
    extract(day from date_day) as day_of_month,
    mod(extract(dayofweek from date_day) + 5, 7) + 1 as day_of_week,   -- ISO: Monday = 1, Sunday = 7
    extract(dayofweek from date_day) in (1, 7) as is_weekend
from dates
