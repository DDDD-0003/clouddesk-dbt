-- tests/assert_ticket_closure_matches_status.sql
-- Business rules:
--   1. Tickets with status 'open' must not have a closed_at timestamp
--   2. Tickets with status 'closed' or 'resolved' must have a closed_at timestamp
--   3. closed_at must not be earlier than opened_at (resolution cannot go back in time)
-- Singular dbt test: the test fails if this query returns any rows.
--
-- Why it matters: is_closed in int_ticket_enriched is derived from closed_at IS NOT NULL, while many
-- reports aggregate by status. If the two contradict each other, status-based reports and is_closed-based
-- closure rates will not reconcile; if closed_at < opened_at, resolution_hours becomes negative and
-- corrupts SLA metrics.

select
    ticket_id,
    account_id,
    status,
    opened_at,
    closed_at
from {{ ref('stg_tickets') }}
where
    -- Rule 1: open ticket that has a closed_at
    (status = 'open' and closed_at is not null)

    -- Rule 2: closed/resolved ticket missing closed_at
    or (status in ('closed', 'resolved') and closed_at is null)

    -- Rule 3: closed_at earlier than opened_at
    or (closed_at is not null and closed_at < opened_at)
