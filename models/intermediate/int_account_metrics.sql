-- Account-level rollup of subscriptions and users.
with accounts as (
    select * from {{ ref('stg_accounts') }}
),

subscriptions as (
    select * from {{ ref('stg_subscriptions') }}
),

users as (
    select * from {{ ref('stg_users') }}
),

sub_rollup as (
    select
        account_id,
        count(*) as total_subscriptions,
        countif(status = 'active') as active_subscriptions,
        -- NULL mrr (sentinel rows) is ignored by sum(): active_mrr is KNOWN MRR only (see README limitations)
        coalesce(sum(case when status = 'active' then mrr end), 0) as active_mrr,
        coalesce(sum(case when status = 'active' then seats end), 0) as active_seats
    from subscriptions
    group by account_id
),

-- Most recently started active subscription per account.
-- (max(plan) would return the alphabetically last plan, 'Team', not the latest one.)
latest_active_plan as (
    select account_id, plan as latest_active_plan
    from (
        select
            account_id,
            plan,
            row_number() over (
                partition by account_id
                order by started_date desc, subscription_id desc
            ) as rn
        from subscriptions
        where status = 'active'
    )
    where rn = 1
),

user_rollup as (
    select
        account_id,
        count(*) as total_users,
        countif(role = 'admin') as admin_users,
        max(last_login_at) as last_user_login_at
    from users
    group by account_id
)

select
    a.account_id,
    a.company_name,
    a.industry,
    a.region,
    a.signup_date,
    coalesce(s.total_subscriptions, 0) as total_subscriptions,
    coalesce(s.active_subscriptions, 0) as active_subscriptions,
    coalesce(s.active_mrr, 0) as active_mrr,
    coalesce(s.active_seats, 0) as active_seats,
    coalesce(p.latest_active_plan, 'No Active Plan') as current_plan,
    coalesce(u.total_users, 0) as total_users,
    coalesce(u.admin_users, 0) as admin_users,
    u.last_user_login_at
from accounts a
left join sub_rollup s on a.account_id = s.account_id
left join latest_active_plan p on a.account_id = p.account_id
left join user_rollup u on a.account_id = u.account_id
