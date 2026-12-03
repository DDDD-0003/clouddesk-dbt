-- Ticket fact table. Grain: one row per support ticket.
select
    ticket_id,
    account_id,
    opened_date,
    opened_at,
    closed_date,
    closed_at,
    updated_at,
    priority,
    category,
    status,
    resolution_hours,
    is_closed,
    1 as ticket_count
from {{ ref('int_ticket_enriched') }}
