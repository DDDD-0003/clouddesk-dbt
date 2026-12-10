# MetroEats Star Schema — Final Project Milestone 3

The MetroEats models are in these folders:

- `models/metroeats/staging/` — 5 staging models, one per source table
- `models/metroeats/intermediate/` — 2 intermediate models
- `models/metroeats/marts/` — 5 dimensions and 2 fact tables, plus `marts.yml` with tests
- `snapshots/metroeats/` — SCD Type 2 snapshot for restaurants
- `tests/metroeats/` — 3 custom SQL tests

The other folders belong to an earlier mini project that shares this dbt project.

---

# CloudDesk dbt Project — ALY6600 Mini-Project 2

CloudDesk is a B2B SaaS company: accounts hold subscriptions and users, and raise support tickets.
This project uses dbt on BigQuery to build a **staging → intermediate → marts** transformation, plus an SCD Type 2 snapshot of subscriptions.

## Architecture (Medallion)

| Layer | Models | Materialization | Purpose |
|---|---|---|---|
| Raw (Bronze) | 4 raw tables in the BigQuery `raw` dataset | — | CSVs uploaded directly, loaded outside dbt (the E and L of ELT) |
| Staging (Silver) | `stg_accounts`, `stg_subscriptions`, `stg_users`, `stg_tickets` | view | One model per source table, `source()` only; cleaning, renaming, type casting |
| Intermediate (Silver) | `int_account_metrics`, `int_ticket_enriched` | view | `ref()` only; account-level rollups, ticket enrichment and resolution time |
| Marts (Gold) | `fct_tickets`, `dim_account`, `dim_date` | table | Star schema, `ref()` only |
| Snapshot | `snap_subscriptions` | snapshot | SCD Type 2, check strategy |

## Data Quality Findings and Handling

| Issue | Layer | Handling |
|---|---|---|
| Inconsistent casing (`Active`/`active`, `Admin`/`admin`, `URGENT`/`high`, `Closed`/`closed`) | staging | Normalized with `lower(trim())` |
| `region = 'NA'` (17 rows) misread as null by pandas; it actually means North America | staging | Keep `'NA'`; only true nulls default to `UNSPECIFIED` |
| `industry` has 4 genuinely missing values | staging | Default to `Unknown` |
| `mrr = 99999` sentinel value (17 rows, 24.3%) | staging | Converted to `NULL`, flagged with new `is_mrr_invalid` column |
| `updated_at` earlier than `started_at` | snapshot | Use check strategy instead of relying on `updated_at` |
| `max(plan)` returns the alphabetically last plan, not the latest | intermediate | `row_number()` ordered by `started_date desc` picks the latest active subscription |

## Key Design Decisions

- **Snapshot uses the check strategy:** `updated_at` is unreliable, so a timestamp strategy would miss changes to plan / seats / mrr. `check_cols = ['plan','seats','mrr','status']`.
- **Snapshot reads `source()`, not staging:** snapshot history cannot be recomputed, so it applies only format normalization (case, whitespace, types) to avoid false versions, and keeps the raw `mrr` (including 99999) so downstream analysis can tell a data correction from a real price decrease.
- **dbt 1.9+ syntax:** `hard_deletes='invalidate'` replaces the legacy `invalidate_hard_deletes`; `schema` replaces `target_schema`.
- **No hardcoded table names:** staging uses `source()` only; all other layers use `ref()` only.

## Tests

Five test types: unique, not_null, accepted_values, relationships, and the custom SQL test `tests/assert_ticket_closure_matches_status.sql`.
The purpose and failure impact of each test is documented in **[TESTS.md](TESTS.md)**.

## How to Run (dbt Cloud + BigQuery)

1. Create a `raw` dataset in BigQuery and upload the 4 CSVs as tables `mp2_accounts`, `mp2_subscriptions`, `mp2_users`, `mp2_tickets`.
2. In dbt Cloud, run in order:

```bash
dbt snapshot
dbt run
dbt test
```

## Known Limitations

- `active_mrr` counts known MRR only; subscriptions with `is_mrr_invalid = true` are excluded, so true revenue is higher than this value.
- `dim_date` ends at `current_date()`, so its row count varies with the run date.
