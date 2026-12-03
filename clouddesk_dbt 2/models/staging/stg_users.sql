with source as (
    select * from {{ source('clouddesk_raw', 'users') }}
),

renamed as (
    select
        cast(user_id as int64) as user_id,
        cast(account_id as int64) as account_id,
        lower(trim(email)) as email,
        lower(trim(role)) as role,              -- unify Admin / admin
        cast(created_at as timestamp) as created_at,
        cast(last_login as timestamp) as last_login_at,
        cast(updated_at as timestamp) as updated_at
    from source
)

select * from renamed
