-- Order lifecycle funnel: how many orders make it through each step,
-- and how many arrive on time. Uses the timestamps rather than the status
-- column alone, because status only tells you where an order ended up.

with steps as (
    select
        count(*)                                                   as placed,
        count(*) filter (where approved_at is not null)            as approved,
        count(*) filter (where shipped_at is not null
                           or status in ('shipped', 'delivered'))  as shipped,
        count(*) filter (where status = 'delivered'
                           and delivered_at is not null)           as delivered,
        count(*) filter (where is_late = false)                    as delivered_on_time,
        count(*) filter (where is_late = false
                           and review_score >= 4)            as on_time_and_4_5_stars
    from mart.fct_orders
    where purchase_month between date '2017-01-01' and date '2018-08-01'
),
unpivoted as (
    unpivot steps on placed, approved, shipped, delivered, delivered_on_time, on_time_and_4_5_stars
    into name step value orders
)
select
    step,
    orders,
    round(100.0 * orders / first_value(orders) over (order by orders desc), 2) as pct_of_placed,
    round(100.0 * orders / lag(orders) over (order by orders desc), 2)          as pct_of_previous_step
from unpivoted
order by orders desc;
