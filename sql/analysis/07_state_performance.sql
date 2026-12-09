-- Per customer state: volume, delivery speed, late rate, and how big a share
-- of the bill is freight. Ranked so the worst-served states float up.

with by_state as (
    select
        customer_state                                   as state,
        count(*)                                         as orders,
        sum(order_value)                                 as revenue,
        avg(delivery_days)                               as avg_delivery_days,
        avg(is_late::int)                                as late_rate,
        sum(freight_value) / sum(order_value)            as freight_share,
        avg(review_score)                                as avg_review
    from mart.fct_orders
    where status = 'delivered'
    group by 1
)
select
    state,
    orders,
    round(revenue, 0)                                    as revenue,
    round(100.0 * revenue / sum(revenue) over (), 2)     as pct_of_revenue,
    round(avg_delivery_days, 1)                          as avg_delivery_days,
    round(100.0 * late_rate, 1)                          as late_pct,
    round(100.0 * freight_share, 1)                      as freight_pct_of_bill,
    round(avg_review, 2)                                 as avg_review,
    rank() over (order by avg_delivery_days desc)        as slowest_rank,
    rank() over (order by late_rate desc)                as late_rank
from by_state
where orders >= 100
order by revenue desc;
