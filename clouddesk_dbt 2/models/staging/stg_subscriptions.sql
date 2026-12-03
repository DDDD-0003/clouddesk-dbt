-- mrr = 99999 is a sentinel value -> converted to NULL and flagged with is_mrr_invalid
with source as (
    select * from {{ source('clouddesk_raw', 'subscriptions') }}
),

renamed as (
    select
        cast(subscription_id as int64) as subscription_id,
        cast(account_id as int64) as account_id,
        initcap(trim(plan)) as plan,
        cast(seats as int64) as seats,
        case when mrr = 99999 then null else cast(mrr as numeric) end as mrr,
        case when mrr = 99999 then true else false end as is_mrr_invalid,
        lower(trim(status)) as status,          -- unify Active / active
        cast(started_at as date) as started_date,
        cast(updated_at as timestamp) as updated_at
    from source
)

select * from renamed
