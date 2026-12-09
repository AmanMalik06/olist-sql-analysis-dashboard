-- Category revenue with a running cumulative share (Pareto).
-- How many categories make up 80% of item revenue?

with cat as (
    select
        category,
        count(distinct order_id)  as orders,
        sum(price)                as item_revenue,
        avg(price)                as avg_price,
        avg(review_score)         as avg_review,
        avg(is_late::int)         as late_rate
    from mart.fct_order_items
    where status not in ('canceled', 'unavailable')
    group by 1
)
select
    row_number() over (order by item_revenue desc)                  as rank,
    category,
    orders,
    round(item_revenue, 0)                                          as item_revenue,
    round(100.0 * item_revenue / sum(item_revenue) over (), 2)      as pct_of_revenue,
    round(100.0 * sum(item_revenue) over (order by item_revenue desc
              rows between unbounded preceding and current row)
          / sum(item_revenue) over (), 2)                           as cumulative_pct,
    round(avg_price, 2)                                             as avg_price,
    round(avg_review, 2)                                            as avg_review,
    round(100.0 * late_rate, 1)                                     as late_pct
from cat
order by item_revenue desc;
