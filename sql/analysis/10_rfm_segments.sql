-- RFM segmentation in SQL. Snapshot date = day after the last order in the data.
-- Frequency is almost always 1 here (~97% buy once), so F is 1 vs 2+ rather than a quintile.

with base as (
    select
        customer_unique_id,
        max(purchased_at)        as last_purchase,
        count(*)                 as frequency,
        sum(order_value)         as monetary
    from mart.fct_orders
    where status = 'delivered'
    group by 1
),
snapshot as (
    select max(last_purchase) + interval 1 day as snap from base
),
scored as (
    select
        b.*,
        date_diff('day', b.last_purchase, s.snap)                  as recency_days,
        ntile(5) over (order by b.last_purchase)                   as r_score,   -- 5 = most recent
        case when b.frequency >= 2 then 2 else 1 end               as f_score,
        ntile(5) over (order by b.monetary)                        as m_score    -- 5 = spends most
    from base b
    cross join snapshot s
),
segmented as (
    select
        *,
        case
            when f_score = 2 and r_score >= 4                 then 'Loyal'
            when f_score = 2                                  then 'Repeat, drifting'
            when r_score >= 4 and m_score >= 4                then 'New big spender'
            when r_score >= 4                                 then 'New'
            when r_score = 3                                  then 'Cooling off'
            when m_score >= 4                                 then 'Lost big spender'
            else 'Lost'
        end as segment
    from scored
)
select
    segment,
    count(*)                                                    as customers,
    round(100.0 * count(*) / sum(count(*)) over (), 1)          as pct_customers,
    round(sum(monetary), 0)                                     as revenue,
    round(100.0 * sum(monetary) / sum(sum(monetary)) over (), 1) as pct_revenue,
    round(avg(recency_days), 0)                                 as avg_recency_days,
    round(avg(monetary), 2)                                     as avg_spend
from segmented
group by segment
order by revenue desc;
