-- How long until a customer's second order, and does the first order's
-- experience (late delivery / bad review) change whether they come back?

with ordered as (
    select
        customer_unique_id,
        purchased_at,
        is_late,
        review_score,
        lead(purchased_at) over (partition by customer_unique_id order by purchased_at) as next_purchase_at,
        customer_order_seq
    from mart.fct_orders
    where status = 'delivered'
),
first_orders as (
    select
        *,
        date_diff('day', purchased_at, next_purchase_at) as days_to_second_order,
        case
            when review_score is null then 'no review'
            when review_score <= 2   then '1-2 stars'
            when review_score = 3    then '3 stars'
            else '4-5 stars'
        end as first_review_bucket
    from ordered
    where customer_order_seq = 1
      -- give everyone at least ~6 months to come back
      and purchased_at < timestamp '2018-03-01'
)
select
    first_review_bucket,
    case when is_late then 'late' else 'on time' end   as first_delivery,
    count(*)                                            as customers,
    round(100.0 * avg((next_purchase_at is not null)::int), 2) as pct_came_back,
    median(days_to_second_order)                        as median_days_to_second_order
from first_orders
where is_late is not null
group by all
order by first_review_bucket, first_delivery;
