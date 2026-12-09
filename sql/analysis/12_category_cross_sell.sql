-- Which categories get bought together in the same order?
-- Self join on order_id, keeping a < b so every pair is counted once.
-- Only ~1% of orders have 2+ categories, so these counts are small, but still useful.

with order_cats as (
    select distinct order_id, category
    from mart.fct_order_items
    where category <> 'unknown'
),
pairs as (
    select
        a.category as category_a,
        b.category as category_b,
        count(*)   as orders_together
    from order_cats a
    join order_cats b
      on a.order_id = b.order_id
     and a.category < b.category
    group by 1, 2
),
cat_orders as (
    select category, count(*) as orders from order_cats group by 1
)
select
    p.category_a,
    p.category_b,
    p.orders_together,
    -- of the orders with A, what % also had B
    round(100.0 * p.orders_together / ca.orders, 2) as pct_of_a_orders,
    round(100.0 * p.orders_together / cb.orders, 2) as pct_of_b_orders
from pairs p
join cat_orders ca on ca.category = p.category_a
join cat_orders cb on cb.category = p.category_b
where p.orders_together >= 10
order by p.orders_together desc
limit 20;
