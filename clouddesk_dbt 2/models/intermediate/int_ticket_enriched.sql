-- Tickets joined to account attributes, with resolution time in hours.
with tickets as (
    select * from {{ ref('stg_tickets') }}
),

accounts as (
    select * from {{ ref('stg_accounts') }}
)

select
    t.ticket_id,
    t.account_id,
    a.company_name,
    a.industry,
    a.region,
    t.opened_at,
    t.opened_date,
    t.closed_at,
    t.closed_date,
    t.priority,
    t.category,
    t.status,
    t.updated_at,
    case
        when t.closed_at is not null
        then round(timestamp_diff(t.closed_at, t.opened_at, second) / 3600.0, 2)
    end as resolution_hours,
    case when t.closed_at is not null then 1 else 0 end as is_closed
from tickets t
inner join accounts a on t.account_id = a.account_id
