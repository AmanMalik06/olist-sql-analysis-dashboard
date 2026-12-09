-- One row per order with everything I keep joining anyway.
-- Most of the analysis queries and the dashboard start from this table.

create schema if not exists mart;

create or replace table mart.fct_orders as
with items as (
    select
        order_id,
        count(*)                    as item_count,
        count(distinct seller_id)   as seller_count,
        sum(price)                  as items_value,
        sum(freight_value)          as freight_value
    from stg.order_items
    group by order_id
)
select
    o.order_id,
    c.customer_unique_id,
    c.state                                         as customer_state,
    c.city                                          as customer_city,
    o.status,
    o.purchased_at,
    o.purchase_month,
    o.approved_at,
    o.shipped_at,
    o.delivered_at,
    o.estimated_delivery_at,
    coalesce(i.item_count, 0)                       as item_count,
    i.seller_count,
    i.items_value,
    i.freight_value,
    i.items_value + i.freight_value                 as order_value,
    p.amount_paid,
    p.main_payment_type,
    p.installments,
    r.review_score,
    r.has_comment,
    -- delivery metrics only make sense for delivered orders with a date
    case when o.status = 'delivered' and o.delivered_at is not null
         then date_diff('day', o.purchased_at, o.delivered_at) end          as delivery_days,
    case when o.status = 'delivered' and o.delivered_at is not null
         then o.delivered_at::date > o.estimated_delivery_at::date end      as is_late,
    case when o.status = 'delivered' and o.delivered_at is not null
         then date_diff('day', o.estimated_delivery_at::date, o.delivered_at::date) end as days_vs_estimate,
    -- order number for this person (1 = first purchase)
    row_number() over (partition by c.customer_unique_id order by o.purchased_at) as customer_order_seq
from stg.orders o
join stg.customers c        using (customer_id)
left join items i           using (order_id)
left join stg.order_payments p using (order_id)
left join stg.order_reviews r  using (order_id);


-- Line-level table with product + seller attributes, for category/seller work.
create or replace table mart.fct_order_items as
select
    i.order_id,
    i.order_item_id,
    i.product_id,
    pr.category,
    i.seller_id,
    s.state                 as seller_state,
    o.customer_state,
    o.purchased_at,
    o.purchase_month,
    o.status,
    i.price,
    i.freight_value,
    o.review_score,
    o.is_late,
    o.delivery_days
from stg.order_items i
join mart.fct_orders o   using (order_id)
left join stg.products pr using (product_id)
left join stg.sellers s   using (seller_id);
