# Test Annotations

| # | Test type | Location |
|---|---|---|
| 1 | unique | `stg_accounts.account_id`, `stg_subscriptions.subscription_id` |
| 2 | not_null | `stg_accounts.account_id`, `stg_subscriptions.account_id` |
| 3 | accepted_values | `stg_subscriptions.status` |
| 4 | relationships | `stg_subscriptions.account_id` → `stg_accounts` |
| 5 | relationships | `stg_tickets.account_id` → `stg_accounts` |
| 6 | Custom SQL | `tests/assert_ticket_closure_matches_status.sql` |

## 1. unique: `stg_accounts.account_id` (and `stg_subscriptions.subscription_id`)
- **Why it matters:** Guards against duplicate primary keys from batch loads or upstream re-exports. All 60 accounts and 70 subscriptions are currently unique.
- **Failure impact:**
  - Ticket path: `int_ticket_enriched` inner-joins `accounts`. If an `account_id` is duplicated, every ticket for that account is copied into multiple rows, inflating ticket counts in `fct_tickets`.
  - Account and revenue path: `int_account_metrics` fans out during its joins, so account counts and `active_mrr` in `dim_account` are double-counted.

## 2. not_null: `stg_accounts.account_id` and `stg_subscriptions.account_id`
- **Why it matters:** Ensures the core primary and foreign keys are never empty. dbt's relationships test silently ignores NULLs (a row with a NULL foreign key passes it), so not_null must be added explicitly to catch records with missing keys.
- **Failure impact:** Without not_null, null-key records slip through validation and fail to match in downstream joins, being silently dropped and understating total revenue and ticket metrics.

## 3. accepted_values: `stg_subscriptions.status` (restricted to `['active', 'churned']`)
- **Why it matters:** Verifies that after staging cleanup, `'active'`/`'Active'` (58 rows combined) and `'churned'` (12 rows) leave only valid states, catching new statuses or un-normalized values.
- **Failure impact:** The raw data contains 20 `'Active'` rows, 34.5% of the 58 active subscriptions. If the staging `lower()` is accidentally removed or broken, `countif(status = 'active')` silently misses those 34% of active subscriptions, severely distorting `active_mrr` and the active plan distribution.

## 4. relationships (subscriptions): `stg_subscriptions.account_id` → `ref('stg_accounts')`
- **Why it matters:** Verifies that all 70 subscriptions have an `account_id` that exists in `stg_accounts`.
- **Failure impact:** `int_account_metrics` starts from `stg_accounts` and LEFT JOINs the subscription rollup. An orphan subscription is silently dropped in that join, so its MRR is never counted in any account's `active_mrr`. Total revenue is understated, and no runtime error is raised.

## 5. relationships (tickets, placement matters): `stg_tickets.account_id` → `ref('stg_accounts')`
- **Why it matters, and why here:** This test must sit in the staging layer. `int_ticket_enriched` uses an INNER JOIN to `stg_accounts`, so orphan tickets are silently filtered out before they ever reach `fct_tickets`. The same test placed on `fct_tickets` would always pass even if the raw data contained orphan tickets; only the staging test can catch the real problem.
- **Failure impact:** Orphan tickets are silently discarded in `int_ticket_enriched`, creating hidden gaps in ticket volume and resolution-time analysis.

## 6. Custom SQL business rule: `assert_ticket_closure_matches_status.sql`
- **Why it matters:** Validates that `status` is consistent with `closed_at` and `opened_at`. Currently 430 tickets have a `closed_at` (298 `'closed'` + 132 `'resolved'`), the 170 `'open'` tickets have no `closed_at`, and every `closed_at >= opened_at`.
- **Failure impact:** `is_closed` in `int_ticket_enriched` is derived from `closed_at IS NOT NULL`, while many reports aggregate by `status`. If the two contradict each other, status-based reports and `is_closed`-based closure rates will not reconcile. If `closed_at < opened_at`, `resolution_hours` turns negative and corrupts SLA response-time metrics.
