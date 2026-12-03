-- SCD Type 2 snapshot on subscriptions.
-- Uses the CHECK strategy because updated_at is unreliable (some values are earlier than started_at),
-- so a timestamp strategy would miss real changes to plan / seats / mrr / status.
-- Reads from source() and applies only format normalization (case, whitespace, types) to avoid
-- false versions; the raw mrr (including the 99999 sentinel) is preserved so downstream models
-- can distinguish a data correction from a real price change.
{% snapshot snap_subscriptions %}

{{
    config(
      schema='snapshots',
      unique_key='subscription_id',
      strategy='check',
      check_cols=['plan', 'seats', 'mrr', 'status'],
      hard_deletes='invalidate'
    )
}}

select
    cast(subscription_id as int64) as subscription_id,
    cast(account_id as int64) as account_id,
    initcap(trim(plan)) as plan,
    cast(seats as int64) as seats,
    cast(mrr as numeric) as mrr,
    lower(trim(status)) as status,
    cast(started_at as date) as started_date,
    cast(updated_at as timestamp) as updated_at
from {{ source('clouddesk_raw', 'subscriptions') }}

{% endsnapshot %}
