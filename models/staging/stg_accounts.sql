-- Note: region = 'NA' means North America, NOT a missing value.
-- (pandas reads 'NA' as NaN by default, which hid 17 North American accounts during profiling.)
with source as (
    select * from {{ source('clouddesk_raw', 'accounts') }}
),

renamed as (
    select
        cast(account_id as int64) as account_id,
        trim(company_name) as company_name,
        coalesce(nullif(initcap(trim(industry)), ''), 'Unknown') as industry,
        case
            when region is null or trim(region) = '' then 'UNSPECIFIED'
            else upper(trim(region))
        end as region,
        cast(signup_date as date) as signup_date,
        cast(updated_at as timestamp) as updated_at
    from source
)

select * from renamed
