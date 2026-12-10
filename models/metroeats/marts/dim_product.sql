-- Product dimension. One row per menu item.
-- price_band and is_food are derived, since the source only has name, category and price.

with items as (

    select * from {{ ref('stg_metroeats__menu_items') }}

)

select
    farm_fingerprint(cast(item_id as string))   as product_key,   -- surrogate key
    item_id,                                                      -- natural key
    item_name,
    item_category,
    base_price,
    case
        when base_price < 8  then 'Low'
        when base_price < 16 then 'Mid'
        else 'High'
    end                                         as price_band,
    item_category != 'Drink'                    as is_food

from items