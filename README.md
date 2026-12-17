# MetroEats Data Warehouse

**ALY6600 Final Project — Mengdi (Doris) Sun**

A dimensional data warehouse for MetroEats, a food-delivery platform, built with dbt on BigQuery. The model turns raw order data into a star schema that supports analysis of revenue, items, discounts, tips, cancellations, and commission by customer, restaurant, product, driver, and date.

- **Repository:** https://github.com/DDDD-0003/clouddesk-dbt/tree/metroeats-m3 (branch `metroeats-m3`)
- **Dashboard:** https://public.tableau.com/app/profile/mengdi.sun/viz/aly6600finaldashboard/1

> This dbt project is shared with an earlier course mini-project (CloudDesk). All MetroEats code lives under the `metroeats/` subfolders listed in [Project Structure](#project-structure); the other folders belong to CloudDesk.

---

## Problem and Business Context

MetroEats earns money when a customer places an order, a restaurant prepares it, and the order is delivered: the platform settles payment, the customer's tip, and the restaurant's commission. That order process is the only process that brings in revenue, so it is the process this warehouse models.

Before this model, answering routine questions — which restaurants earn the most, which categories sell, how much commission the platform collects, which restaurants cancel too often — meant repeating the same cleaning rules inside every query: excluding outlier lines, handling missing discounts, and counting revenue from delivered orders only. Worse, some measures silently produced wrong answers. A tip belongs to a whole order, but stored on every order line it gets counted once per item when summed — an error that actually occurred during exploratory analysis (Milestone 2). The goal of this warehouse is to apply each business rule once, at load time, so every downstream query and dashboard view is consistent by construction.

---

## Data Source

The source data is the MetroEats operational dataset used throughout this course (Milestones 1–3), covering customers, restaurants, menu items, drivers, orders, and order lines. The modeled tables live in BigQuery (project `final-project-milestone-1`, dataset `dbt_dddd0003_metroeats`). The raw source tables (`fp_orders`, `fp_customers`, `fp_restaurants`, `fp_menu_items`, `fp_drivers`) are declared in `models/metroeats/staging/_sources.yml` and live in the `metroeats` dataset.

Row counts in the modeled star schema:

| Table | Rows |
|---|---|
| dim_customer | 200 |
| dim_date | 401 |
| dim_driver | 30 |
| dim_product | 150 |
| dim_restaurant | 40 |
| fct_order_lines | 5,011 |
| fct_orders | 2,600 |

Orders span 2024-01-01 to 2025-02-04.

Known characteristics of the source data that shaped the design:

- Order status has multiple spellings in the raw data and is standardized during staging.
- Some order lines carry `quantity = 99`, treated as outliers. They are kept and flagged rather than deleted, so the rule stays visible and reversible.
- Line discounts can be NULL; a NULL discount means no discount.
- There is no `unit_cost` in the source, so gross margin cannot be computed.
- Browsing behavior is not recorded, so funnel/conversion questions cannot be answered.

---

## Architecture Overview

The pipeline is a dbt project with three layers:

```
raw source tables
      │
      ▼
staging       one model per source table: rename, type-cast, standardize
      │       (declared with {{ source() }})
      ▼
intermediate  business rules: quantity-99 flag, net_revenue, order subtotals
      │
      ▼
marts         star schema: 5 dimensions + 2 fact tables (built with {{ ref() }})
```

### Pipeline DAG

![dbt lineage graph: sources → staging → intermediate → marts](images/dbt_dag.png)

To regenerate the lineage graph yourself:

```bash
dbt docs generate
dbt docs serve
```

In dbt Cloud, open **Docs** (or the lineage tab in Studio) after a build.

---

## Dimensional Model

### Star schema

Two fact tables share conformed dimensions:

```
                     dim_product
                          │
dim_customer ──┬── fct_order_lines ──┬── dim_restaurant
               │                     │
dim_date ──────┤                     ├── dim_driver
               │                     │
               └──── fct_orders ─────┘
```

### Fact tables

| Table | Grain | Measures |
|---|---|---|
| fct_order_lines | One row per item line in an order, keyed by (order_id, line_number) | quantity, unit_price, discount_amount, net_revenue |
| fct_orders | One row per order | tip_amount, order_subtotal, line_count |

### Dimensions

Each dimension has a surrogate key generated with BigQuery's `farm_fingerprint` — a 64-bit hash of the natural key, for example `-9142586270102516767` (dim_restaurant hashes the snapshot's `dbt_scd_id`, so each version gets its own key) — and keeps the source ID as a natural key. dim_date uses a `YYYYMMDD` integer key. Because the keys are large signed integers, set them to string type in BI tools; as numbers they can lose precision and break joins.

| Dimension | Context | Key attributes |
|---|---|---|
| dim_customer | Who ordered | customer_name, email, zip, city, state, loyalty_tier, signup_date |
| dim_restaurant | Who cooked, and where | restaurant_name, cuisine, zip, city, state, commission_rate, is_active |
| dim_product | What was ordered | item_name, item_category, base_price, price_band, is_food |
| dim_driver | Who delivered | driver_name, vehicle_type, region, hire_date, status |
| dim_date | When | full_date, year, quarter, month, day, weekday, is_weekend |

`order_id`, `line_number`, `order_status`, and `payment_method` stay in the fact tables as degenerate dimensions. Both facts share dim_customer, dim_restaurant, dim_driver, and dim_date; only fct_order_lines joins dim_product, because only lines have items.

### Design decisions

- **Two fact tables, because of the tip.** Line-level measures (revenue, units, discount) live in fct_order_lines; order-level measures (tip, subtotal, line count) live in fct_orders, where each is stored once and sums correctly. An order-grain-only model would lose item, category, and per-line discount analysis; a per-unit grain would add nothing.
- **Revenue definition.** `net_revenue = unit_price × quantity − discount_amount`, with NULL discount treated as 0, and revenue counts delivered orders only. It is stored precomputed rather than calculated in every query, because the rule has three parts that are easy to get wrong; computing it once at load keeps all downstream queries consistent.
- **Platform earnings are commission:** `net_revenue × commission_rate`, calculated in queries from the restaurant dimension.
- **Edge cases stay in the data.** Lines with quantity = 99 are kept with an `is_quantity_outlier` flag; cancelled orders are kept with their `order_status`, because the cancellation rate is itself a business question. Orders with no items produce no line rows but still produce one fct_orders row with `line_count = 0`, so order counts and cancellation rates stay correct.

---

## Slowly Changing Dimensions

Most attributes are **Type 1** (corrections overwrite). Two attributes on dim_restaurant are **Type 2**: `commission_rate` and `is_active`, tracked by the dbt snapshot `snap_metroeats__restaurants` in `snapshots/metroeats/` (check strategy on `commission_rate` and `is_active`, written to the `dbt_dddd0003_metroeats_snapshots` dataset). Source rows for restaurants 41 and 42 are excluded: they are duplicate re-entries of restaurants 1 and 2 with no orders or menu items (Milestone 1).

Why: two of the top ten restaurants by commission are now inactive. If a rate changes, past commission must use the rate in effect on the order date, and a closed restaurant's past orders should still show it was open when they were placed. Type 1 would silently rewrite that history. Fact rows point to the restaurant version valid on the order date.

`loyalty_tier` on dim_customer is deliberately Type 1: the business has not defined how tiers are assigned (see Key Findings), so tier history would have no clear meaning.

**Honest status:** the Type 2 mechanism is built (`effective_date`, `expiration_date`, `is_current`), but the current dim_restaurant holds one version per restaurant — all 40 rows have `effective_date = 1900-01-01` and `is_current = TRUE`. The snapshot has effectively run once, or the source did not change between runs, so no history has accumulated yet. See Limitations.

---

## Testing Strategy

Tests encode business rules, so a broken rule fails the build instead of silently changing a number.

- **Generic tests** in `models/metroeats/marts/marts.yml`, each with a description of the business risk it guards:
  - `unique` + `not_null` on the surrogate keys of dim_customer, dim_restaurant, and dim_product, and on `order_id` in fct_orders — a duplicate key would double revenue, commission, units, or tips for every row joined to it.
  - `relationships` from fct_order_lines `restaurant_key` → dim_restaurant and `product_key` → dim_product — an unmatched key would drop orders from revenue and category totals (the restaurant join depends on the Type 2 date ranges having no gaps).
  - `accepted_values` on `order_status` (Delivered, Cancelled) and `payment_method` (Card, PayPal, Apple Pay) — the raw columns had five spellings each, and a new variant would silently fall out of filtered queries.
- **Singular tests** in `tests/metroeats/`:
  - `assert_metroeats_order_line_key_unique` — (order_id, line_number) is unique in fct_order_lines; order_id + item_id is not, because 23 orders list the same item twice.
  - `assert_metroeats_net_revenue_not_negative` — net revenue is never negative; a negative value would mean a discount was applied twice or to the wrong line.
  - `assert_metroeats_one_current_version_per_restaurant` — each restaurant has exactly one current version in dim_restaurant, so current-state reports neither double-count nor drop it.
- **Checks verified during the dashboard build** on the exported tables: every fact-table key has a matching dimension row (no orphans), and every order's `order_subtotal` equals the sum of its lines' `net_revenue`.
- **Gaps to close next:** there are no staging-layer tests, and dim_customer, dim_driver, and dim_date keys in the fact tables have no `relationships` tests yet; the quantity-99 flag and the subtotal consistency between the two fact tables are also good candidates for singular tests.

`dbt build` runs all tests together with the models.

---

## How to Run the Pipeline

A new team member should be able to clone and run the project from this README alone. The project was developed in **dbt Cloud**; the steps below use **dbt Core**, which works the same way locally.

### 1. Prerequisites

- Python with dbt and the BigQuery adapter: `pip install dbt-bigquery`
- Access to the BigQuery project `final-project-milestone-1`, including the raw MetroEats source tables.

### 2. Authenticate to BigQuery

Either interactively:

```bash
gcloud auth application-default login
```

or with a service account key: set `method: service-account` and `keyfile:` in the profile below. Never commit a key file to the repository.

### 3. Create `~/.dbt/profiles.yml`

The profile name must match the `profile:` value in `dbt_project.yml`, which is `clouddesk` (the project is shared with the CloudDesk mini-project).

```yaml
clouddesk:                       # must match profile: in dbt_project.yml
  target: dev
  outputs:
    dev:
      type: bigquery
      method: oauth              # or service-account with keyfile:
      project: final-project-milestone-1
      dataset: dbt_yourname      # your personal prefix; see note below
      location: US               # match the location of your BigQuery datasets
      threads: 4
```

### 4. Clone, switch branch, and build

```bash
git clone https://github.com/DDDD-0003/clouddesk-dbt.git
cd clouddesk-dbt
git checkout metroeats-m3
dbt deps     # only needed if packages.yml exists
dbt build --select path:models/metroeats path:snapshots/metroeats
```

The `--select` builds only the MetroEats models and snapshot (and runs their tests), skipping the CloudDesk models that share this project. A plain `dbt build` also works but builds both projects.

### Why the output dataset is called `dbt_dddd0003_metroeats`

The output dataset name is assembled from two parts: the `dataset:` value in the profile (here `dbt_dddd0003`, a personal prefix) plus the custom schema configured on the MetroEats models (`metroeats`), joined with an underscore. That is why the star-schema tables land in `dbt_dddd0003_metroeats` rather than a dataset named `metroeats`. With your own prefix, your tables land in `<your_prefix>_metroeats`.

> **Note:** a separate dataset named `metroeats_star` also exists in the BigQuery project. It contains **empty** tables created manually from DDL during Milestone 3 design work; it is not dbt output. Ignore it so nobody mistakes it for the modeled tables.

### 5. Reproduce the dashboard

Tableau Desktop Public Edition cannot connect to BigQuery directly, so:

1. Export each of the seven tables in `dbt_dddd0003_metroeats` (five dimensions, two facts) as a CSV file.
2. In Tableau, connect to the CSVs and rebuild the star schema with relationships: `fct_orders` at the center, related to dim_customer, dim_date, dim_driver, and dim_restaurant on their surrogate keys and to fct_order_lines on `order_id`; dim_product relates to fct_order_lines on `product_key`.
3. Set the hash keys and ZIP codes to string type (see Limitations).

Or simply open the published dashboard: https://public.tableau.com/app/profile/mengdi.sun/viz/aly6600finaldashboard/1

---

## Dashboard (Milestone 4)

**Live dashboard:** https://public.tableau.com/app/profile/mengdi.sun/viz/aly6600finaldashboard/1

![MetroEats dashboard](images/dashboard.png)

The dashboard queries the star schema, not the raw tables: the seven modeled tables were exported from `dbt_dddd0003_metroeats` and related in Tableau with `fct_orders` at the center.

![Tableau data source: fct_orders at the center, related to the five dimensions and fct_order_lines; dim_product relates through fct_order_lines](images/tableau_data_source.png)

### Business questions and views

The dashboard is laid out in three rows, one per business question.

**1. When do customers order, and do they spend more on weekends?**
- *Orders by day of week* — count of distinct orders by `dim_date.weekday`, colored by `is_weekend`. All orders placed are counted (including cancelled).
- *Average order value by day of week* — average `order_subtotal` from fct_orders, delivered orders only, excluding orders with an outlier line.

**2. What drives revenue, and does the commission rate hurt restaurants?**
- *Revenue by cuisine* — sum of `net_revenue` by `dim_restaurant.cuisine`.
- *Revenue by item category and price band* — sum of `net_revenue` by `dim_product.item_category`, stacked by `price_band`.
- *Average revenue per restaurant by commission tier* — calculated field `SUM([Net Revenue]) / COUNTD([Restaurant Id])` by `commission_rate`, with the number of restaurants in each tier labeled (n) and an average line.

**3. Where do cancellations happen?**
- *Cancellation rate by city* — calculated field `SUM(IF [Order Status] = "Cancelled" THEN 1 ELSE 0 END) / COUNTD([Order Id])` by `dim_customer.city`, labeled with order counts.
- *Cancellation rate by vehicle type* — same measure by `dim_driver.vehicle_type`.
- *Top 10 drivers by cancellation rate* — same measure by driver, colored by vehicle type, limited to the top 10 with a Top N filter.

### Interactivity

- A **City** filter (from dim_customer) applies to every view on the dashboard.
- Clicking a bar in the city view **cross-filters** the other views, so any finding can be checked within a single city before acting on it.

### Data decisions

- Revenue and average order value count **delivered orders only** and **exclude quantity-outlier lines** (quantity = 99): cancelled orders earn nothing, and the outlier lines are data errors, not sales.
- The cancellation rate is computed over **all orders**; excluding cancelled orders from its own denominator would hide the thing being measured.
- Revenue views use fct_order_lines; order counts, order value, and cancellation views use fct_orders, so each measure is read at its own grain.

### Findings and actions

**Orders by day of week.** Monday has the most orders (~400) and Thursday the fewest (~340); weekends are not busier than weekdays overall.
*Action:* staff drivers and restaurant capacity by day-of-week volume rather than assuming a weekend peak.

**Average order value.** With outlier lines included, average order value appears to swing between about $55 and $78 by weekday, which looks like real variation in spending. Excluding them, it is stable at about $34–37 every day.
*Action:* there is no weekend spending premium to price around; monitor the quantity-99 rate as a data-quality metric, since a few bad lines can double an average.

**Revenue by cuisine.** Revenue is evenly spread: Salads leads at about $9,500 and Vegan is lowest at about $7,000 across ten cuisines.
*Action:* the platform is not dependent on any single cuisine; growth efforts can target lower-ranked cuisines without risking a core segment.

**Revenue by category and price band.** High-price items are the largest revenue segment in every category, most clearly in Dessert and Entree; Side and Appetizer rely more on mid-price items. Excluding outlier lines also changed the ranking — with them included, Dessert looked three times larger and Entree ranked second.
*Action:* feature high-price items in menu placement; for Sides and Appetizers, test bundling mid-price items into higher-value combos.

**Commission tiers.** By total revenue, higher commission tiers look worse (about $28K at 12% down to about $12K at 20%), but the tiers hold 14, 11, 9, and 6 restaurants. Average revenue per restaurant is nearly the same in every tier (about $1,950–2,190).
*Action:* do not conclude that higher rates suppress sales, and do not renegotiate rates on the total-revenue view alone. With only 6–14 restaurants per tier, this is a correlation, not proof of no effect.

**Cancellations by city.** The overall cancellation rate is 11.4%. Denver (about 15%), Portland, and Chicago are highest; Boston is lowest (about 8%). Each city has 220–491 orders, so the gaps are real but amount to a dozen or so orders.
*Action:* start operational reviews in Denver, Portland, and Chicago.

**Cancellations by vehicle and driver.** Bike deliveries cancel at about 13%, versus about 11% for cars and scooters, and three of the four highest-rate drivers ride bikes. Filtering to Boston, the gap between vehicle types disappears, so the difference may relate to where bikes are used rather than the vehicle itself.
*Action:* check bike delivery distances and city mix before changing vehicle policy. Each driver has only about 72–100 orders, so use driver rates to decide whom to look at, not to judge individual drivers.

---

## Key Findings

From the analysis built on this model (Milestones 2–4):

- **Top restaurants are close, and the leader is a data-quality warning.** The top 10 restaurants by delivered revenue range from $3,085 (first) to $2,363 (tenth). Four of the ten have no menu items in the menu table, and the top earner is one of them — revenue analysis by item or category silently misses these restaurants.
- **Category rankings mostly follow menu size.** Dessert sells the most units but also has the most items (37); every category sells roughly 42–45 units per item. Entree ranks fourth by units but third by revenue, ahead of Side.
- **Loyalty tier does not track ordering frequency.** 56 customers placed more than 15 orders; the most frequent (28 orders) is Bronze tier, and all three tiers average about 13 orders. Until the business defines the tier rule, tier history has no clear meaning — which is why loyalty_tier is Type 1 in the model.
- **Per-customer spend and total revenue tell different city stories.** Seattle customers spend the most per customer on average ($492). Austin has the highest total revenue only because it has more customers (40); per customer it ranks fifth.
- **Cancellations concentrate in a few restaurants.** The platform-wide cancellation rate is about 11.4%; nine restaurants exceed 15%. Most have only 60–80 orders, so two or three cancellations move their rate a lot — small-sample rates need care before acting on them.
- **Commission history matters.** Two of the top ten restaurants by commission are now inactive, which is the concrete reason commission_rate and is_active are Type 2: current-state reporting would misstate past earnings.
- **Model totals.** Delivered net revenue is $81,751 (2024-01-01 to 2025-02-04, 62 quantity-outlier lines excluded); platform commission on that revenue is about $12,618; the cancellation rate is 11.42% (297 of 2,600 orders); and the average tip on delivered orders with a tip recorded is $3.07 (1,888 orders).
- **Cuisine revenue is evenly spread; category revenue is not.** By cuisine, Salads leads at $9,514 and Vegan is lowest at $7,025 across ten cuisines. By item category, Dessert ($20,722) and Drink ($19,332) together account for about half of delivered net revenue, ahead of Entree ($15,017), Side ($14,136), and Appetizer ($12,544).

*Note on revenue definitions:* the Milestone 2 figures above were computed on gross revenue (unit_price × quantity, discounts ignored). From Milestone 3 onward, and in the dashboard, revenue is net of discounts as defined in the design decisions, so Milestone 2 dollar figures are not directly comparable to the model totals.

---

## Assumptions and Limitations

- **No margin analysis.** The source has no unit_cost, so profitability beyond commission cannot be measured. Adding cost data is the single highest-value source improvement.
- **No browsing data.** Only completed order activity is recorded, so conversion and abandonment questions are out of scope.
- **Order status is final-state only.** If the platform starts recording status history (placed → accepted → delivered), order_status as a degenerate dimension cannot absorb it; status would need its own event fact or Type 2 handling, and the cancellation rate would need redefining by status date.
- **Discounts are line-level only.** An order-level promo cannot enter the line-grain fact without an allocation rule; until that rule exists, order-level discounts belong in fct_orders. (Counting an order as "discounted" if any line has a discount overstates promo usage and should not be read as a promo rate.)
- **Reference-data gaps.** Several high-revenue restaurants have no menu items, and customer city is looked up from ZIP with no address history; both limit item- and geography-level analysis.
- **Type 2 history has not accumulated yet.** dim_restaurant currently holds one version per restaurant (40 rows, effective_date all 1900-01-01, is_current all TRUE): the snapshot mechanism is in place, but it has effectively run once, or the source did not change between runs. Until snapshots run on a schedule against changing source data, point-in-time commission reporting is designed for but not yet demonstrated.
- **Dashboard data is a CSV snapshot.** Tableau Desktop Public Edition cannot connect to BigQuery directly, so the dashboard runs on exported CSVs and does not refresh automatically; re-exporting the seven tables is required to update it.
- **ZIP codes lose leading zeros in CSV.** Exporting turned 02108 into 2108; ZIP (and the 64-bit hash surrogate keys) must be set to string type in Tableau, or geography and joins can break silently.
- **Small samples.** Each driver has only about 72–100 orders and each commission tier only 6–14 restaurants, so a few orders can swing a rate. Treat these views as pointers for investigation, not as verdicts, and note that no statistical significance tests were run.
- **Shared dbt project.** MetroEats shares a dbt project with the CloudDesk mini-project; use the `--select` command above to build only MetroEats.

**Future work:** incremental loads instead of full refreshes; a data-quality dashboard tracking the quantity-99 rate, missing menu items, and status-spelling drift; staging-layer tests, the missing relationships tests, and singular tests for the quantity-99 flag and subtotal consistency between the two fact tables; and, if cost and status-history data become available, margin measures and a status event fact.

---

## Project Structure

```
clouddesk-dbt/                  (branch: metroeats-m3)
├── dbt_project.yml
├── README.md
├── images/                     # README screenshots
│   ├── dashboard.png
│   ├── tableau_data_source.png
│   └── dbt_dag.png
├── models/
│   └── metroeats/
│       ├── staging/            # _sources.yml + 5 staging models, one per source table
│       ├── intermediate/       # int_metroeats__order_lines, int_metroeats__orders
│       └── marts/              # 5 dimensions + 2 fact tables, marts.yml with tests
├── snapshots/
│   └── metroeats/              # snap_metroeats__restaurants (Type 2)
└── tests/
    └── metroeats/              # 3 singular SQL tests
```

Everything outside the `metroeats/` subfolders belong to the earlier CloudDesk mini-project that shares this dbt project.
