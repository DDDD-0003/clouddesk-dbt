-- Each restaurant should have exactly one current version in dim_restaurant.
-- If a restaurant had two current versions, a query filtered on is_current
-- would count it twice and double its share of commission.
-- If it had none, it would vanish from current-state reports.
-- Returns rows that break the rule; the test passes when it returns none.

select
    restaurant_id,
    countif(is_current) as current_versions

from {{ ref('dim_restaurant') }}
group by restaurant_id
having countif(is_current) != 1