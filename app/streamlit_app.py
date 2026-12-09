"""
Olist marketplace dashboard.

Reads the two parquet files that scripts/build_db.py exports and queries them
with DuckDB, so every number here comes from SQL (same logic as sql/analysis/).

    streamlit run app/streamlit_app.py
"""
from datetime import date
from pathlib import Path

import duckdb
import pandas as pd
import plotly.express as px
import plotly.graph_objects as go
import streamlit as st

DATA = Path(__file__).resolve().parents[1] / "data" / "processed"

BLUE = "#257de0"
BLUE_LIGHT = "#9dc8f7"
ORANGE = "#f47230"
RED = "#dc3c3d"
GREY = "#c2c2c2"
INK_2 = "#666666"
GRID = "#e7e7e7"

st.set_page_config(page_title="Olist marketplace dashboard", layout="wide")


@st.cache_resource
def get_con():
    con = duckdb.connect()
    con.execute(f"create view orders as select * from read_parquet('{(DATA / 'fct_orders.parquet').as_posix()}')")
    con.execute(f"create view items as select * from read_parquet('{(DATA / 'fct_order_items.parquet').as_posix()}')")
    return con


@st.cache_data
def q(sql, params=None):
    return get_con().execute(sql, params or []).df()


def style(fig, height=340):
    fig.update_layout(
        height=height,
        margin=dict(l=10, r=10, t=30, b=10),
        plot_bgcolor="white",
        paper_bgcolor="white",
        font=dict(family="system-ui, -apple-system, Segoe UI, sans-serif", color="#191919"),
        hoverlabel=dict(bgcolor="white", font_color="#191919"),
        showlegend=False,
    )
    fig.update_xaxes(showgrid=False, linecolor=GREY, tickfont_color=INK_2, title_font_color=INK_2)
    fig.update_yaxes(gridcolor=GRID, zeroline=False, tickfont_color=INK_2, title_font_color=INK_2)
    return fig


# ---------- filters ----------
st.title("Olist marketplace: sales, delivery and customers")
st.caption(
    "Real orders from Olist, a Brazilian e-commerce marketplace (Sep 2016 - Oct 2018, ~99k orders). "
    "Revenue is in Brazilian reais (R$). Source code and SQL: see the GitHub repo."
)

all_states = q("select distinct customer_state as s from orders order by 1")["s"].tolist()

f1, f2 = st.columns([2, 3])
with f1:
    period = st.slider(
        "Purchase month",
        min_value=date(2017, 1, 1),
        max_value=date(2018, 8, 1),
        value=(date(2017, 1, 1), date(2018, 8, 1)),
        format="MMM YYYY",
    )
with f2:
    states = st.multiselect("Customer state (empty = all of Brazil)", all_states, default=[])

start = date(period[0].year, period[0].month, 1)
end = date(period[1].year, period[1].month, 1)
state_list = states or all_states

# every query below gets this filter
WHERE = "purchase_month between ? and ? and list_contains(?, customer_state)"
P = [start, end, state_list]

# ---------- KPI tiles ----------
kpi = q(
    f"""
    select
        count(*)                                                            as orders,
        count(distinct customer_unique_id)                                  as customers,
        sum(order_value) filter (where status not in ('canceled','unavailable')) as revenue,
        avg(order_value) filter (where status not in ('canceled','unavailable')) as aov,
        avg(delivery_days)                                                  as delivery_days,
        avg(is_late::int)                                                   as late_rate,
        avg(review_score)                                                   as review
    from orders
    where {WHERE}
    """,
    P,
).iloc[0]

if kpi["orders"] == 0:
    st.warning("No orders for this filter.")
    st.stop()

c = st.columns(6)
rev = kpi["revenue"]
c[0].metric("Revenue", f"R$ {rev / 1e6:,.2f}M" if rev >= 1e6 else f"R$ {rev / 1e3:,.0f}k")
c[1].metric("Orders", f"{kpi['orders']:,.0f}")
c[2].metric("Avg order value", f"R$ {kpi['aov']:,.0f}")
c[3].metric("Avg delivery time", f"{kpi['delivery_days']:.1f} days")
c[4].metric("Delivered late", f"{100 * kpi['late_rate']:.1f}%")
c[5].metric("Avg review", f"{kpi['review']:.2f} / 5")

tab1, tab2, tab3, tab4 = st.tabs(["Sales", "Delivery & reviews", "Customers", "Categories & sellers"])

# ---------- Sales ----------
with tab1:
    monthly = q(
        f"""
        select purchase_month as month,
               count(*) as orders,
               sum(order_value) as revenue
        from orders
        where {WHERE} and status not in ('canceled','unavailable')
        group by 1 order by 1
        """,
        P,
    )
    monthly["mom"] = monthly["revenue"].pct_change() * 100

    left, right = st.columns([3, 2])
    with left:
        st.subheader("Monthly revenue")
        fig = go.Figure(
            go.Scatter(
                x=monthly["month"], y=monthly["revenue"], mode="lines+markers",
                line=dict(color=BLUE, width=2), marker=dict(size=8, color=BLUE),
                customdata=monthly[["orders", "mom"]],
                hovertemplate="%{x|%b %Y}<br>R$ %{y:,.0f}<br>%{customdata[0]:,} orders"
                              "<br>MoM %{customdata[1]:+.1f}%<extra></extra>",
            )
        )
        fig.update_yaxes(title="R$", tickformat="~s")
        fig.update_xaxes(hoverformat="%b %Y")
        st.plotly_chart(style(fig), width="stretch")
        st.caption("Black Friday (Nov 2017) is the single biggest month. Growth flattens through 2018.")

    with right:
        st.subheader("Orders by weekday and hour")
        heat = q(
            f"""
            select dayofweek(purchased_at) as dow, hour(purchased_at) as hr, count(*) as orders
            from orders where {WHERE} group by 1, 2
            """,
            P,
        )
        days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        grid = heat.pivot(index="dow", columns="hr", values="orders").reindex(range(7)).fillna(0)
        fig = go.Figure(
            go.Heatmap(
                z=grid.values, x=list(range(24)), y=days,
                colorscale=[[0, "#f4f9ff"], [0.5, "#6aabf1"], [1, "#0e3d7e"]],
                xgap=2, ygap=2, colorbar=dict(title="orders", thickness=10),
                hovertemplate="%{y} %{x}:00<br>%{z:,} orders<extra></extra>",
            )
        )
        fig.update_xaxes(title="hour of day", dtick=3)
        fig.update_yaxes(autorange="reversed", showgrid=False)
        st.plotly_chart(style(fig), width="stretch")
        st.caption("Orders peak on weekdays between 10am and 4pm. Monday is the busiest day, Saturday the quietest.")

    st.subheader("Payment method and installments")
    pay = q(
        f"""
        select main_payment_type as method,
               count(*) as orders,
               avg(installments) as avg_installments,
               avg((installments > 1)::int) as pct_installments
        from orders
        where {WHERE} and status not in ('canceled','unavailable') and main_payment_type is not null
        group by 1 order by orders desc
        """,
        P,
    )
    pay["share"] = pay["orders"] / pay["orders"].sum()
    fig = px.bar(pay, x="share", y="method", orientation="h", text=pay["share"].map("{:.0%}".format))
    fig.update_traces(marker_color=BLUE, textposition="outside", cliponaxis=False,
                      customdata=pay[["orders", "avg_installments"]],
                      hovertemplate="%{y}<br>%{customdata[0]:,} orders<br>avg %{customdata[1]:.1f} installments<extra></extra>")
    fig.update_xaxes(visible=False)
    fig.update_yaxes(title=None, autorange="reversed", showgrid=False)
    st.plotly_chart(style(fig, 220), width="stretch")

# ---------- Delivery & reviews ----------
with tab2:
    left, right = st.columns(2)
    with left:
        st.subheader("Review score by arrival vs promised date")
        buckets = q(
            f"""
            select
                case
                    when days_vs_estimate <= -8 then '8+ days early'
                    when days_vs_estimate <= -1 then '1-7 days early'
                    when days_vs_estimate = 0   then 'on the day'
                    when days_vs_estimate <= 3  then '1-3 days late'
                    when days_vs_estimate <= 7  then '4-7 days late'
                    else '8+ days late'
                end as bucket,
                min(days_vs_estimate) as sort_key,
                count(*) as orders,
                avg(review_score) as avg_review,
                avg((review_score = 1)::int) as one_star
            from orders
            where {WHERE} and days_vs_estimate is not null and review_score is not null
            group by 1 order by sort_key
            """,
            P,
        )
        colors = [BLUE if "early" in b or b == "on the day" else RED for b in buckets["bucket"]]
        fig = go.Figure(
            go.Bar(
                x=buckets["bucket"], y=buckets["avg_review"], marker_color=colors,
                text=buckets["avg_review"].map("{:.2f}".format), textposition="outside",
                customdata=buckets[["orders", "one_star"]],
                hovertemplate="%{x}<br>avg review %{y:.2f}<br>%{customdata[0]:,} orders"
                              "<br>%{customdata[1]:.0%} gave 1 star<extra></extra>",
            )
        )
        fig.update_yaxes(range=[0, 5.3], title="avg review (1-5)")
        st.plotly_chart(style(fig), width="stretch")
        st.caption("Blue = on time or early, red = late. Being early barely helps; being late wrecks the score.")

    with right:
        st.subheader("Late delivery rate by customer state")
        by_state = q(
            f"""
            select customer_state as state,
                   count(*) as orders,
                   avg(is_late::int) as late_rate,
                   avg(delivery_days) as delivery_days,
                   sum(freight_value) / sum(order_value) as freight_share
            from orders
            where {WHERE} and is_late is not null
            group by 1 having count(*) >= 30
            order by late_rate desc
            """,
            P,
        )
        fig = px.bar(by_state, x="state", y="late_rate")
        fig.update_traces(
            marker_color=ORANGE,
            customdata=by_state[["orders", "delivery_days", "freight_share"]],
            hovertemplate="%{x}<br>%{y:.1%} late<br>%{customdata[1]:.1f} days on average"
                          "<br>freight = %{customdata[2]:.0%} of the bill<br>%{customdata[0]:,} orders<extra></extra>",
        )
        fig.update_yaxes(tickformat=".0%", title="share delivered late")
        fig.update_xaxes(title=None)
        st.plotly_chart(style(fig), width="stretch")
        st.caption("States with fewer than 30 delivered orders in the filter are hidden.")

    st.subheader("Order funnel")
    funnel = q(
        f"""
        select
            count(*) as "Placed",
            count(*) filter (where approved_at is not null) as "Payment approved",
            count(*) filter (where shipped_at is not null or status in ('shipped','delivered')) as "Shipped",
            count(*) filter (where status = 'delivered' and delivered_at is not null) as "Delivered",
            count(*) filter (where is_late = false) as "Delivered on time",
            count(*) filter (where is_late = false and review_score >= 4) as "On time + 4-5 star review"
        from orders where {WHERE}
        """,
        P,
    ).T.reset_index()
    funnel.columns = ["step", "orders"]
    funnel["pct"] = funnel["orders"] / funnel["orders"].iloc[0]
    fig = px.bar(funnel, x="orders", y="step", orientation="h",
                 text=funnel["pct"].map("{:.1%}".format))
    fig.update_traces(marker_color=BLUE, textposition="inside", insidetextanchor="end",
                      textfont_color="white",
                      hovertemplate="%{y}<br>%{x:,} orders<extra></extra>")
    fig.update_yaxes(autorange="reversed", title=None, showgrid=False)
    fig.update_xaxes(title=None, tickformat=",")
    st.plotly_chart(style(fig, 280), width="stretch")

# ---------- Customers ----------
with tab3:
    st.subheader("Cohort retention: % of each month's new customers who ordered again")
    cohort = q(
        f"""
        with first as (
            -- state = where they lived on their first order
            select customer_unique_id,
                   min(purchase_month) as cohort,
                   arg_min(customer_state, purchased_at) as state
            from orders where status not in ('canceled','unavailable')
            group by 1
        ),
        cohort_size as (
            select cohort, count(*) as n from first
            where list_contains(?, state) group by 1
        ),
        act as (
            select distinct o.customer_unique_id, f.cohort,
                   date_diff('month', f.cohort, o.purchase_month) as m
            from orders o join first f using (customer_unique_id)
            where o.status not in ('canceled','unavailable')
              and list_contains(?, f.state)
        )
        select a.cohort, a.m, count(*) * 1.0 / any_value(s.n) as rate
        from act a join cohort_size s using (cohort)
        where a.cohort between ? and ? and a.m between 1 and 12
        group by a.cohort, a.m
        """,
        [state_list, state_list, start, min(end, date(2018, 7, 1))],
    )
    if cohort.empty:
        st.info("Not enough repeat customers in this filter to draw cohorts.")
    else:
        grid = cohort.pivot(index="cohort", columns="m", values="rate").sort_index()
        fig = go.Figure(
            go.Heatmap(
                z=grid.values * 100, x=[f"M{m}" for m in grid.columns],
                y=[d.strftime("%b %Y") for d in grid.index],
                colorscale=[[0, "#f4f9ff"], [0.5, "#6aabf1"], [1, "#0e3d7e"]],
                xgap=2, ygap=2, colorbar=dict(title="%", thickness=10),
                hovertemplate="cohort %{y}, %{x}<br>%{z:.2f}% ordered again<extra></extra>",
            )
        )
        fig.update_xaxes(title="months after first order (M1 = the month after)", type="category")
        fig.update_yaxes(autorange="reversed", showgrid=False)
        st.plotly_chart(style(fig, 460), width="stretch")
    st.caption(
        "Retention is tiny: in any month after the first order, well under 1% of a cohort comes back. "
        "About 97% of customers only ever place one order, so this is an acquisition business."
    )

    st.subheader("Customer segments (RFM)")
    rfm = q(
        f"""
        with base as (
            select customer_unique_id, max(purchased_at) as last_purchase,
                   count(*) as frequency, sum(order_value) as monetary
            from orders where {WHERE} and status = 'delivered'
            group by 1
        ),
        scored as (
            select *, ntile(5) over (order by last_purchase) as r,
                      ntile(5) over (order by monetary) as mon
            from base
        )
        select
            case
                when frequency >= 2 and r >= 4 then 'Loyal'
                when frequency >= 2            then 'Repeat, drifting'
                when r >= 4 and mon >= 4       then 'New big spender'
                when r >= 4                    then 'New'
                when r = 3                     then 'Cooling off'
                when mon >= 4                  then 'Lost big spender'
                else 'Lost'
            end as segment,
            count(*) as customers,
            sum(monetary) as revenue,
            avg(monetary) as avg_spend
        from scored group by 1 order by revenue desc
        """,
        P,
    )
    rfm["% customers"] = rfm["customers"] / rfm["customers"].sum()
    rfm["% revenue"] = rfm["revenue"] / rfm["revenue"].sum()
    st.dataframe(
        rfm[["segment", "customers", "% customers", "revenue", "% revenue", "avg_spend"]],
        hide_index=True, width="stretch",
        column_config={
            "% customers": st.column_config.ProgressColumn(format="percent", min_value=0, max_value=1),
            "% revenue": st.column_config.ProgressColumn(format="percent", min_value=0, max_value=1),
            "revenue": st.column_config.NumberColumn(format="R$ %.0f"),
            "avg_spend": st.column_config.NumberColumn("avg spend", format="R$ %.0f"),
        },
    )
    st.caption("Recency is relative to the last order in the selected period.")

# ---------- Categories & sellers ----------
with tab4:
    cats = q(
        f"""
        select category,
               count(distinct order_id) as orders,
               sum(price) as revenue,
               avg(review_score) as avg_review,
               avg(is_late::int) as late_rate
        from items
        where {WHERE} and status not in ('canceled','unavailable')
        group by 1 order by revenue desc
        """,
        P,
    )
    cats["cum_share"] = cats["revenue"].cumsum() / cats["revenue"].sum()
    n80 = int((cats["cum_share"] < 0.8).sum()) + 1

    left, right = st.columns([3, 2])
    with left:
        st.subheader("Top 15 categories by revenue")
        top = cats.head(15)
        fig = px.bar(top, x="revenue", y="category", orientation="h")
        fig.update_traces(marker_color=BLUE, customdata=top[["orders", "avg_review", "cum_share"]],
                          hovertemplate="%{y}<br>R$ %{x:,.0f}<br>%{customdata[0]:,} orders"
                                        "<br>avg review %{customdata[1]:.2f}"
                                        "<br>cumulative share %{customdata[2]:.0%}<extra></extra>")
        fig.update_yaxes(autorange="reversed", title=None, showgrid=False)
        fig.update_xaxes(title="item revenue (R$)", tickformat="~s")
        st.plotly_chart(style(fig, 460), width="stretch")
        st.caption(f"{n80} of {len(cats)} categories make up 80% of item revenue.")

    with right:
        st.subheader("Category size vs review")
        fig = px.scatter(cats[cats["orders"] >= 50], x="orders", y="avg_review", hover_name="category",
                         log_x=True)
        fig.update_traces(marker=dict(size=9, color=BLUE, line=dict(width=2, color="white")),
                          hovertemplate="%{hovertext}<br>%{x:,} orders<br>avg review %{y:.2f}<extra></extra>")
        fig.update_xaxes(title="orders (log scale)", dtick=1)
        fig.update_yaxes(title="avg review")
        st.plotly_chart(style(fig, 460), width="stretch")
        st.caption("Categories with at least 50 orders. Office furniture and bed/bath sit at the bottom.")

    st.subheader("Seller scorecard (30+ delivered orders)")
    sellers = q(
        f"""
        with s as (
            select seller_id, any_value(seller_state) as state,
                   count(distinct order_id) as orders, sum(price) as revenue,
                   avg(review_score) as avg_review, avg(is_late::int) as late_rate
            from items where {WHERE} and status = 'delivered'
            group by 1 having count(distinct order_id) >= 30
        )
        select *, ntile(4) over (order by revenue desc) as quartile
        from s order by revenue desc
        """,
        P,
    )
    sellers["seller"] = sellers["seller_id"].str[:8]
    sellers["flag"] = "ok"
    sellers.loc[sellers["quartile"] == 1, "flag"] = "top seller"
    bad = (sellers["avg_review"] < 3.8) | (sellers["late_rate"] > 0.12)
    sellers.loc[(sellers["quartile"] == 1) & bad, "flag"] = "top seller, service problem"
    sellers.loc[(sellers["quartile"] > 1) & (sellers["avg_review"] < 3.5), "flag"] = "review risk"
    only_flagged = st.toggle("Only show sellers with a problem", value=False)
    view = sellers[sellers["flag"].isin(["top seller, service problem", "review risk"])] if only_flagged else sellers
    st.dataframe(
        view[["seller", "state", "orders", "revenue", "avg_review", "late_rate", "flag"]],
        hide_index=True, width="stretch", height=380,
        column_config={
            "revenue": st.column_config.NumberColumn(format="R$ %.0f"),
            "avg_review": st.column_config.NumberColumn("avg review", format="%.2f"),
            "late_rate": st.column_config.NumberColumn("late %", format="percent"),
        },
    )

st.divider()
st.caption(
    "Data: Olist Brazilian E-Commerce Public Dataset (CC BY-NC-SA 4.0). "
    "Late = delivered after the estimated delivery date shown to the customer."
)
