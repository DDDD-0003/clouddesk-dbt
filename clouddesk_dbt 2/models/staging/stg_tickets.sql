with source as (
    select * from {{ source('clouddesk_raw', 'tickets') }}
),

renamed as (
    select
        cast(ticket_id as int64) as ticket_id,
        cast(account_id as int64) as account_id,
        cast(opened_at as timestamp) as opened_at,
        cast(opened_at as date) as opened_date,
        cast(closed_at as timestamp) as closed_at,   -- NULL = ticket still open (valid)
        cast(closed_at as date) as closed_date,
        lower(trim(priority)) as priority,           -- unify URGENT / high
        initcap(trim(category)) as category,
        lower(trim(status)) as status,               -- unify Closed / closed
        cast(updated_at as timestamp) as updated_at
    from source
)

select * from renamed
