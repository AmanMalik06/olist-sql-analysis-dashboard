-- Monthly acquisition cohorts: of the people who first bought in month X,
-- what % bought again 1, 2, 3... months later.
-- Has to use customer_unique_id. customer_id is new on every order, so using it
-- would make retention look like exactly 0%.

with first_purchase as (
    select
        customer_unique_id,
        min(purchase_month) as cohort_month
    from mart.fct_orders
    where status not in ('canceled', 'unavailable')
    group by 1
),
activity as (
    select distinct
        o.customer_unique_id,
        f.cohort_month,
        date_diff('month', f.cohort_month, o.purchase_month) as month_number
    from mart.fct_orders o
    join first_purchase f using (customer_unique_id)
    where o.status not in ('canceled', 'unavailable')
),
cohort_size as (
    select cohort_month, count(*) as customers
    from first_purchase
    group by 1
)
select
    a.cohort_month,
    s.customers                                                  as cohort_size,
    a.month_number,
    count(*)                                                     as active_customers,
    round(100.0 * count(*) / s.customers, 2)                     as retention_pct
from activity a
join cohort_size s using (cohort_month)
where a.cohort_month between date '2017-01-01' and date '2018-07-01'
  and a.month_number between 0 and 12
group by a.cohort_month, s.customers, a.month_number
order by a.cohort_month, a.month_number;
