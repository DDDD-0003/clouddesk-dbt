-- SCD Type 2 snapshot for restaurants.
-- Tracks commission_rate and is_active, the two Type 2 attributes in my SCD table.
-- If a rate changes, past orders still join to the row that was valid on the order date,
-- so commission is calculated at the rate in effect at the time.
-- Restaurants 41 and 42 are left out: they re-enter restaurants 1 and 2 with
-- different casing and have no orders or menu items (Milestone 1).

{% snapshot snap_metroeats__restaurants %}

{{
    config(
        schema='metroeats_snapshots',
        unique_key='restaurant_id',
        strategy='check',
        check_cols=['commission_rate', 'is_active']
    )
}}

select
    restaurant_id,
    restaurant_name,
    cuisine,
    zip,
    city,
    state,
    commission_rate,
    is_active

from {{ ref('stg_metroeats__restaurants') }}
where restaurant_id not in (41, 42)

{% endsnapshot %}