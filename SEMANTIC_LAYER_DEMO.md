# One answer in Claude and Google Sheets

**Demo question:** “Across all available orders, what were gross order revenue
and return rate for each current customer segment?”

Both clients query dbt's Semantic Layer. dbt joins `fct_orders` to
`dim_customers` via the `customer` entity, then computes the same metrics for
each segment. Segments are current, not historical. Customers without orders
don't contribute to these order metrics.

## Before the demo

Have an admin publish the reviewed definitions through an approved deployment
job in the project's Semantic Layer environment. Use that same project and
environment in both clients. Make sure their Snowflake credentials are
read-only, can read the required models, and have equivalent data visibility.
Don't put tokens into Claude prompts, spreadsheet cells, or this repo.

## Claude

1. Copy the MCP Endpoint URL from dbt **Account settings → Access URLs**.
2. In Claude, go to **Customize → Connectors → Add custom connector**, enter the
   URL, and sign in to dbt via OAuth. Allow access to the demo project.
   See the [dbt Claude connector guide](https://docs.getdbt.com/docs/dbt-ai/integrate-mcp-claude).
3. Enable the dbt connector in the chat and paste this prompt:

   > Across all available orders, what were gross order revenue and return
   > rate for each current customer segment? Use dbt's Semantic Layer
   > `query_metrics` tool for project 9407. Query `total_amount` and
   > `return_rate`, grouped only by `customer__customer_segment`, with no date
   > or status filter and no top-N limit. Return every segment and preserve
   > the metric values; don't calculate from SQL or sample rows.

## Google Sheets

1. Install [Semantic Layer for Sheets](https://docs.getdbt.com/docs/platform-integrations/semantic-layer/gsheets).
   Open it from **Extensions**. Copy the **Host** and **Environment ID** from
   the demo project's Semantic Layer settings and authenticate in the add-on
   with an authorized personal or mapped service token.
2. In the add-on menu, open **Saved Queries** and run **Lifetime Order
   Performance by Customer Segment**. To build the same query manually,
   select **Total Order Amount** and **Return Rate**, group by
   `customer__customer_segment`, and leave time range, filters, and limit unset.
3. Compare one row per segment, regardless of row order. Compare the raw
   revenue and rate, not the display formatting (a decimal rate of `0.05`
   displays as `5%`). Don't sum or average the segmented rates. If results
   differ, check deployment, filters, and both credentials' row visibility.

## Follow-up: the first-to-second order funnel

Ask Claude to query `repeat_purchase_rate_30d` by `metric_time` at month grain,
with no filters or row limit. In Sheets, run **Monthly Repeat Purchase Cohorts**.
MetricFlow matches customers' first and second placed orders, including two
orders placed on the same day. Each row is a first-order month. Recent cohorts
may not have had time to convert; don't compare partial cohorts with mature ones.
In Claude, ask for the Semantic Layer's compiled SQL to show how dbt matches the
events instead of averaging monthly percentages or calculating a new metric.
