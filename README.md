# dbt Fundamentals — dbt Platform Technical Demo

This customer-facing technical demo is built for **dbt v2** on Snowflake. It uses a familiar Jaffle Shop story to show how teams develop, review, deploy, and consume analytics on the dbt platform. The repo is a place to try newer dbt capabilities, with **dbt Wizard** and **dbt State** as two focal points. It’s a demo project, not a production reference architecture.

## dbt State Demo

Use an authenticated dbt State setup and a writable, isolated Snowflake demo target. Start with `fct_orders` and make sure its upstream relations are available in the target or through configured deferral. After each run, review the **Explain** tab in dbt platform or use `dbt state explain --verbose -s fct_orders` with dbt v2.

- **First run:** establish a result or show a clone from an eligible prior build. A clone is not guaranteed.
- **Repeat without changes:** look for a skip when the existing relation is eligible for reuse. Use Explain if dbt rebuilds instead.
- **Change the logic and rerun:** inspect the rebuild reason and trace the downstream impact of the change.

The project sets a model-level `lag_tolerance` of `6h` for the `prod` target name and `5m` for other targets in [`dbt_project.yml`](dbt_project.yml). That setting tunes reuse; it does not enable the service by itself. `state:modified+` selects what PR CI checks, deferral resolves refs to existing relations, and dbt State decides whether a selected node can be skipped, cloned, or needs to build.

[PROJECT_OVERVIEW.md](PROJECT_OVERVIEW.md) is a dated snapshot, and [fusion_migration_summary.md](fusion_migration_summary.md) records an earlier migration checkpoint. Neither is the source of truth for current inventory or job status.

## Design

The project follows a staging → intermediate → marts pattern:

```text
raw.jaffle_shop ──> staging/jaffle_shop ───────────────┐
raw.stripe ───────> staging/stripe ──> intermediate ───┼──> marts/finance/fct_orders
state_demo ───────> staging/state_demo ─> intermediate ┘              │
                                                                      ├──> marts/marketing/dim_customers
                                                                      ├──> customer order summary
                                                                      └──> lifecycle and retention aggregates
```

Materialization defaults are defined in `dbt_project.yml`:

- `staging`: views that rename and standardize source data.
- `intermediate`: views by default, with the dense lifecycle-window model explicitly materialized as a table.
- `marts`: tables for reporting and semantic consumption.

### Core marts

- `fct_orders` — one row per order. Combines Jaffle Shop orders, pivoted Stripe payments, and optional `state_demo` fulfillment/refund enrichment. This is the central finance fact and primary metric source.
- `dim_customers` — one row per customer. Adds order history, lifetime gross and net value, refund totals, order cadence, and behavioural segments. This model contains PII.
- `mrt_customer_order_summary` — dashboard-ready customer rollup of ordering, payment, fulfillment, refund, and segmentation measures.
- `agg_customer_lifecycle_daily` — daily lifecycle monitoring by lookback window, customer segment, and lifecycle state.
- `agg_customer_retention_cohorts` — monthly first-order cohort retention and revenue analysis.
- `time_spine_daily`, `time_spine_yearly`, and `fiscal_calendar` — standard and custom calendar spines for time-based analysis.

### Semantic Layer

The Semantic Layer is configured directly on the published marts:

- `fct_orders` exposes the order and customer entities, order date/status dimensions, and order metrics including revenue, net revenue, refunds, order count, average order value, return rate, gift-card rate, and month-to-date cumulative revenue.
- `dim_customers` exposes customer attributes and a derived customer value tier.
- Saved queries provide weekly revenue by status and monthly return analysis.
- Exposures document the weekly finance and daily customer-spend dashboards.

Try the [Claude and Google Sheets Semantic Layer demo](SEMANTIC_LAYER_DEMO.md)
to compare the same governed answer in both clients, then explore repeat-purchase cohorts.

Cross-model ratio metrics intentionally live on `fct_orders`, which keeps common MetricFlow queries on a single semantic model and avoids an unnecessary semantic join.

## Data sources

| Source | Location | Purpose |
|---|---|---|
| `jaffle_shop` | `raw.jaffle_shop` | Customers and orders |
| `stripe` | `raw.stripe` | Payment transactions |
| `state_demo` | `analytics.dbt_cbuckley` | Generated campaigns, order items, shipments, and refunds used to demonstrate state-aware development |

`state_demo` is supplemental demo data, not a system-of-record source. The marts preserve all Jaffle Shop orders and default missing enrichment measures to zero.

## Customer lifecycle configuration

The lifecycle feature table creates a dense customer × date × lookback-window data set. Its range and windows are controlled in `dbt_project.yml`:

```yaml
vars:
  customer_lifecycle_as_of_start_date: '2018-01-01'
  customer_lifecycle_as_of_end_date: current_date
  customer_lifecycle_window_days: [7, 14, 30, 60, 90, 180, 365, 730, 1095, 1460, 1825, 2555]
```

Models tagged `slow_agg` can be expensive because the dense lifecycle model grows with customers, dates, and configured windows. Override these vars for bounded development runs when appropriate.

## Project structure

```text
models/
  staging/       Source-aligned cleanup for Jaffle Shop, Stripe, and state_demo
  intermediate/  Payment, fulfillment, order-history, and lifecycle logic
  marts/         Finance, marketing, calendar, semantic models, and saved queries
snapshots/        Order-status history using the check strategy
seeds/            Country reference data
analyses/         Non-materialized exploratory SQL
macros/           Shared SQL helpers
```

## Working with the Project

Use **dbt v2** and a configured Snowflake development profile with read access to the demo sources. Verify the runtime with `dbt --version`. From the repo root, install dependencies, parse the project, and compile a single model:

```bash
dbt deps
dbt parse --no-partial-parse
dbt compile --select fct_orders
```

Parse and compile do not replace tests against Snowflake. Before running a build, confirm the active target and whether deferral can resolve upstream refs. Run warehouse validation only in an approved development target or isolated PR CI environment. For example, on a configured `dev` target:

```bash
dbt build --target dev --select fct_orders
```

Include downstream dependents when the change affects them. For exploratory dev runs that touch `slow_agg`, bound the date range and window list with the [lifecycle vars](#customer-lifecycle-configuration). Do not omit affected models from required PR CI.

### Local DuckDB checks

Run fast local validation without connecting to Snowflake:

```bash
dbt parse --target duckdb
dbt compile --target duckdb --empty
```

The `duckdb` target uses an in-memory DuckDB database, so nothing is persisted
and no warehouse credentials are required. `--empty` builds schema-only
relations, so source tables are represented with zero rows instead of reading
Snowflake. This validates SQL, refs, source references, and YAML
configuration end to end, including the snapshot. It does not run data tests
against real data, and `dbt build`/`dbt run` against this target is not
supported. Treat these checks as local feedback, not evidence that Snowflake tests or PR CI passed.
Models fall back to `static_analysis: baseline` on this target
because the Snowflake source schemas are not available in the local DuckDB
session; `dev` and `prod` keep strict analysis.

Project-wide model defaults use `static_analysis: strict` on `dev` and `prod`.
A small number of calendar helper models opt into baseline analysis where
required.

## Documentation and ownership

Model grains, column definitions, tests, domains, and ownership metadata live alongside the models in YAML. Published marts are tagged by domain (`finance` or `marketing`) and as `published`; use those tags for targeted builds and discovery.

See [AGENTS.md](AGENTS.md) for contributor guardrails and the [SQL style guide](dbt-styleguide.md) for conventions. Use the [PR template](.github/pull_request_template.md) to record impact, validation, and what needs human review.

## Admin handoff: PR CI and human approval

The repo no longer defines a CI-triggered merge workflow. A GitHub and dbt Cloud admin must configure and verify the live gate:

1. **Isolate dbt CI.** In project `9407`, keep the native PR trigger and `dbt build --select state:modified+` on `AdvancedCI Build` (job `326695`). Move the existing job from environment `23193` to a dedicated CI environment with a Snowflake role that can write to temporary PR schemas but not to production. Keep `23193` as the deferral baseline and verify that it has a successful run with usable artifacts and upstream relations. Reuse the job rather than creating a second PR check.
2. **Protect `main`.** Confirm the native dbt Cloud check name and integration source on a test PR before making that check required. Require PRs and at least one approving human review from someone other than the author, dismiss stale approvals on new commits, block direct pushes, and do not grant automation a bypass. Disable repository auto-merge so a human performs the merge. After the workflow removal lands, retire `AUTOMERGE` only after confirming that nothing else uses it.
3. **Prove the gate works.** Use a disposable PR with a harmless model change. Verify that CI reports on the current commit, builds the changed model and its downstream dependents in a temporary PR schema, and makes no production writes. Confirm a green PR without approval and an approved PR with pending or failing CI both stay blocked. Push another commit to verify stale approval is dismissed, then confirm a human can merge after fresh approval and passing CI.
