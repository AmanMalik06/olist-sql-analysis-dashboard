# Olist E-commerce: SQL Analysis + Live Dashboard

**Live dashboard:** https://aman-olist-dashboard.streamlit.app

I wanted one project where SQL does the heavy lifting, on real data that's actually messy, not a clean CSV someone already prepared. So I took the Olist dataset (about 100k real orders from a Brazilian online marketplace, spread over 9 tables), loaded it into DuckDB, cleaned it in SQL, and wrote the analysis as plain `.sql` files. The dashboard runs on the same tables, so you can filter by month and state and see the numbers change.

The question I kept coming back to: **what actually drives bad reviews, and does it stop people from coming back?** Short answer: late delivery, and almost nobody comes back anyway.

![Dashboard, delivery tab](images/dash_delivery.png)

## What I found

- **Late delivery is the review killer.** Orders that arrive early or on time average **4.2-4.3 stars**. 4-7 days late drops it to **2.1**, and 8+ days late to **1.7**, with about 70% of those being 1-star reviews. Nothing else I looked at (price, category, state) moves reviews anywhere near this much.
- **Delivery estimates are heavily padded.** Customers are promised ~24 days on average but get their order in ~12.5. The median order arrives **12 days early** and 74% arrive 8+ days early. Arriving very early barely improves the review (4.32 vs 4.20), so a tighter, more honest estimate at checkout probably costs nothing in reviews and could help conversion.
- **The north-east gets a worse deal.** 21% of orders to Alagoas (AL) and 17% to Maranhão (MA) arrive late, vs 4.5% in São Paulo. Freight is also ~12% of the bill in SP but ~20% in MA, RO and AM. Same platform, very different experience depending on where you live.
- **This is a one-purchase business.** Of 96,096 customers, only **3.1%** ever placed a second order, and in any month after the first order, under 1% of a cohort comes back. A bad first experience lowers that a bit (2.8% vs 4.1% for late + 1-2 stars vs on time + 4-5 stars), but even the happy customers mostly don't return. Growth here is about acquisition, and retention is a whole problem of its own.
- **Black Friday matters.** Nov 2017 was the biggest month (R$1.17M, +53% vs October). After that, monthly revenue sits flat around R$1.0-1.15M through Aug 2018, so the fast 2017 growth had stopped.
- **18 of 74 categories make 80% of revenue.** Health & beauty, watches & gifts and bed/bath/table are the top 3. Office furniture is the worst-reviewed big category (3.49 avg) and has one of the higher late rates.
- **Installments go up with basket size.** On credit card, 40% of orders under R$50 are split into installments, but 92% of R$500+ orders are, averaging 7 installments. Offering installments clearly matters for high-ticket items.
- **25 of the top-quartile sellers have a service problem** (avg review under 3.8 or more than 12% late). Those are the ones worth a conversation, since they're big enough to drag down the platform's overall rating.

## The data

[Olist Brazilian E-Commerce Public Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), released by Olist under CC BY-NC-SA 4.0. Real, anonymised orders from Sep 2016 to Oct 2018. Prices are in Brazilian reais (R$).

```
customers ─┐
           orders ── order_items ── products ── category_translation
           │    │                └─ sellers
           │    ├─ order_payments
           │    └─ order_reviews
geolocation (zip prefix -> lat/lng)
```

The raw CSVs are ~125 MB so they're not in the repo; `scripts/download_data.py` fetches them.

### Data quality problems I found (and what I did)

`sql/01_data_quality_checks.sql` runs every time the database is rebuilt. These are the ones that mattered:

| Problem | Rows | What I did |
|---|---|---|
| `customer_id` is new on every order, the real person is `customer_unique_id` | 3,345 extra ids | Used `customer_unique_id` for anything about customers. Using `customer_id` makes repeat rate look like 0%. |
| Zip codes stored as numbers, leading zero lost (01037 -> 1037) | 23,995 | Read as text, `lpad(..., 5, '0')` |
| Geolocation has ~50 rows per zip prefix, some points outside Brazil | 981k dupes, 42 outside | Dropped out-of-bounds points, kept the median lat/lng per prefix |
| Same city spelled different ways (sao paulo / são paulo / sa£o paulo) | 8,556 prefixes | Not used for joins, state is clean so I group by state |
| Orders with more than one review | 547 | Kept the latest answered review (`qualify row_number()`) |
| Orders with no line items | 775 | Kept in the funnel, excluded from revenue |
| Carrier pickup date before the purchase date | 166 | Set to null, didn't guess |
| "Delivered" orders with no delivery date | 8 | Excluded from delivery-time metrics |
| Products with no category | 610 | Labelled `unknown` so they don't vanish from group-bys |
| Categories missing from the translation table | 2 | Mapped by hand |
| Payment type `not_defined` / zero-value payments | 3 / 9 | Dropped from payment rollups |
| Paid amount differs from items + freight by > R$1 | 312 orders | Left as is, flagged. Mostly voucher/interest differences. |

## The SQL

Everything is DuckDB SQL (Postgres-style). Build order:

| File | What it does |
|---|---|
| `sql/00_load_raw.sql` | Loads the CSVs into a `raw` schema |
| `sql/01_data_quality_checks.sql` | 19 checks in one `union all` |
| `sql/02_staging.sql` | Cleaned `stg` tables (dedupe, fix types, translate) |
| `sql/03_fct_orders.sql` | `mart.fct_orders` (one row per order) and `mart.fct_order_items` |

Analysis queries in `sql/analysis/` (results saved to `outputs/`):

| Query | Question | SQL used |
|---|---|---|
| `01_kpi_overview` | Headline numbers | `filter` aggregates |
| `02_monthly_trends` | Revenue, MoM, YoY, YTD | `lag`, moving average with window frames, running `sum` partitioned by year |
| `03_order_funnel` | Where do orders drop off? | `unpivot`, `first_value`, `lag` |
| `04_cohort_retention` | Do customers come back? | CTE chain, `date_diff` month offsets |
| `05_repeat_purchase_gap` | Does a bad first order stop a second one? | `lead`, conditional buckets |
| `06_delivery_vs_reviews` | How much does lateness cost in stars? | `case` bucketing |
| `07_state_performance` | Which states are badly served? | `rank()`, `sum() over ()` share of total |
| `08_category_pareto` | Which categories make 80% of revenue? | cumulative window sum |
| `09_seller_scorecard` | Big sellers with bad service | `ntile`, `percent_rank` |
| `10_rfm_segments` | Customer segments | `ntile` scoring, nested windowed aggregates |
| `11_payments_installments` | Installments vs basket size | `group by all` |
| `12_category_cross_sell` | Which categories are bought together? | self join on `order_id` |

A few of these use DuckDB conveniences (`qualify`, `group by all`, `arg_max`, `unpivot`). In Postgres you'd swap `qualify` for a subquery on `row_number()` and `arg_max` for `distinct on`, the rest runs as is.

## Dashboard

`app/streamlit_app.py`. It reads the two mart tables (exported to `data/processed/*.parquet`, ~12 MB) and queries them with DuckDB, so every chart is a SQL query with the filters passed in as parameters.

Four tabs: **Sales** (monthly revenue, weekday x hour heatmap, payment mix), **Delivery & reviews** (the chart above, late rate by state, order funnel), **Customers** (cohort heatmap, RFM segments), **Categories & sellers** (top categories, size vs review, seller scorecard with a "show only problem sellers" toggle).

| Sales | Customers |
|---|---|
| ![](images/dash_sales.png) | ![](images/dash_customers.png) |

## Run it yourself

```bash
pip install -r requirements.txt
python scripts/download_data.py      # ~125 MB of CSVs into data/raw/
python scripts/build_db.py           # builds olist.duckdb, prints the quality checks, exports parquet
python scripts/run_analysis.py       # runs sql/analysis/*.sql, saves outputs/*.csv
streamlit run app/streamlit_app.py
```

You only need the first and last line to look at the dashboard, since the parquet files are committed.

## What I'd do next

- Pull in the Olist marketing funnel dataset (leads -> closed sellers) and connect it to seller performance.
- Run the review text (Portuguese) through a simple sentiment model to see what people complain about when the delivery *wasn't* late.
- Estimate how much revenue the north-east states would gain if their late rate matched the south-east.
