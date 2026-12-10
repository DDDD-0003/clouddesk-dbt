-- Staging model for fp_menu_items. Grain: one row per menu item.
-- restaurant_id is kept for completeness but not used downstream:
-- in 97.4% of order lines it disagrees with the restaurant on the order (Milestone 1).

with source as (

    select * from {{ source('metroeats', 'fp_menu_items') }}

),

renamed as (

    select
        cast(item_id as int64)              as item_id,
        cast(restaurant_id as int64)        as listed_restaurant_id,
        trim(item_name)                     as item_name,
        initcap(trim(item_category))        as item_category,   -- Appetizer, Entree, Side, Dessert, Drink
        cast(base_price as numeric)         as base_price

    from source

)

select * from renamed