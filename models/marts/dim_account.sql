-- Account dimension
select
    account_id,
    company_name,
    industry,
    region,
    signup_date,
    current_plan,
    total_subscriptions,
    active_subscriptions,
    active_mrr,
    active_seats,
    total_users,
    admin_users,
    last_user_login_at
from {{ ref('int_account_metrics') }}
