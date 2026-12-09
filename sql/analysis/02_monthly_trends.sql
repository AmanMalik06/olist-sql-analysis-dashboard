-- Monthly revenue with MoM growth, 3-month moving average and a running total.
-- Sep/Oct/Dec 2016 and Sep/Oct 2018 only have a handful of orders (data starts/ends there),
-- so I keep Jan 2017 - Aug 2018.

with monthly as (
    select
        purchase_month                         as month,
        count(*)                               as orders,
        count(distinct customer_unique_id)     as customers,
        sum(order_value)                       as revenue
    from mart.fct_orders
    where status not in ('canceled', 'unavailable')
      and purchase_month between date '2017-01-01' and date '2018-08-01'
    group by 1
)
select
    month,
    orders,
    customers,
    round(revenue, 0)                                                   as revenue,
    round(revenue / orders, 2)                                          as aov,
    round(100.0 * (revenue - lag(revenue) over w) / lag(revenue) over w, 1) as mom_growth_pct,
    round(avg(revenue) over (w rows between 2 preceding and current row), 0) as revenue_3m_avg,
    round(sum(revenue) over (partition by year(month) order by month), 0) as ytd_revenue,
    -- same month last year, only exists for 2018
    round(100.0 * (revenue - lag(revenue, 12) over w) / lag(revenue, 12) over w, 1) as yoy_growth_pct
from monthly
window w as (order by month)
order by month;
