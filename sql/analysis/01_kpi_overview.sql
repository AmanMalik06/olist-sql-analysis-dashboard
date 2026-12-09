-- Headline numbers for the whole period.
-- Revenue = item price + freight on orders that weren't canceled/unavailable.

select
    count(*)                                                         as orders,
    count(distinct customer_unique_id)                               as customers,
    round(sum(order_value) filter (where status not in ('canceled', 'unavailable')), 0) as revenue_brl,
    round(avg(order_value) filter (where status not in ('canceled', 'unavailable')), 2) as avg_order_value,
    round(100.0 * avg(case when status = 'delivered' then 1 else 0 end), 2)            as pct_delivered,
    round(100.0 * avg(case when status in ('canceled', 'unavailable') then 1 else 0 end), 2) as pct_canceled,
    round(avg(delivery_days), 1)                                     as avg_delivery_days,
    round(100.0 * avg(is_late::int), 2)                              as pct_late,
    round(avg(review_score), 2)                                      as avg_review,
    round(100.0 * count(distinct customer_unique_id) filter (where customer_order_seq = 2)
          / count(distinct customer_unique_id), 2)                   as pct_customers_with_repeat
from mart.fct_orders;
