-- Seller scorecard. Sellers with at least 30 orders, split into revenue quartiles,
-- then flag the ones that are big but have bad service (late + low reviews).

with seller_stats as (
    select
        seller_id,
        any_value(seller_state)                  as seller_state,
        count(distinct order_id)                 as orders,
        sum(price)                               as revenue,
        count(distinct category)                 as categories,
        avg(review_score)                        as avg_review,
        avg(is_late::int)                        as late_rate,
        min(purchased_at)                        as first_sale,
        max(purchased_at)                        as last_sale
    from mart.fct_order_items
    where status = 'delivered'
    group by seller_id
),
scored as (
    select
        *,
        ntile(4) over (order by revenue desc)    as revenue_quartile,
        percent_rank() over (order by avg_review) as review_pct_rank
    from seller_stats
    where orders >= 30
)
select
    seller_id,
    seller_state,
    orders,
    round(revenue, 0)                            as revenue,
    revenue_quartile,
    round(avg_review, 2)                         as avg_review,
    round(100.0 * late_rate, 1)                  as late_pct,
    categories,
    date_diff('day', first_sale, last_sale)      as days_active,
    case
        when revenue_quartile = 1 and (avg_review < 3.8 or late_rate > 0.12) then 'top seller, service problem'
        when revenue_quartile = 1                                            then 'top seller'
        when avg_review >= 4.5 and late_rate < 0.05                          then 'small but excellent'
        when avg_review < 3.5                                                then 'review risk'
        else 'ok'
    end                                          as flag
from scored
order by revenue desc;
