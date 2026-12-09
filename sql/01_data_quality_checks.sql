-- Data quality checks on the raw tables.
-- Each row = one check. `issues` > 0 means something I have to deal with in staging.
-- build_db.py prints this table so I can see it every time I rebuild.

with checks as (

    select 'orders: duplicate order_id' as check_name,
           count(*) - count(distinct order_id) as issues
    from raw.orders

    union all
    select 'orders: delivered but no delivery date',
           count(*)
    from raw.orders
    where order_status = 'delivered' and order_delivered_customer_date is null

    union all
    select 'orders: handed to carrier before purchase',
           count(*)
    from raw.orders
    where order_delivered_carrier_date < order_purchase_timestamp

    union all
    select 'orders: approved before purchase',
           count(*)
    from raw.orders
    where order_approved_at < order_purchase_timestamp

    union all
    select 'orders: no line items',
           count(*)
    from raw.orders o
    where not exists (select 1 from raw.order_items i where i.order_id = o.order_id)

    union all
    select 'orders: no payment record',
           count(*)
    from raw.orders o
    where not exists (select 1 from raw.order_payments p where p.order_id = o.order_id)

    union all
    select 'customers: customer_id is per order, not per person (extra ids)',
           count(distinct customer_id) - count(distinct customer_unique_id)
    from raw.customers

    union all
    select 'customers: zip prefix lost its leading zero',
           count(*)
    from raw.customers
    where length(customer_zip_code_prefix) < 5

    union all
    select 'reviews: duplicate review_id',
           count(*) - count(distinct review_id)
    from raw.order_reviews

    union all
    select 'reviews: orders with more than one review',
           count(*)
    from (select order_id from raw.order_reviews group by order_id having count(*) > 1)

    union all
    select 'products: missing category',
           count(*)
    from raw.products
    where product_category_name is null

    union all
    select 'products: category with no English translation',
           count(distinct p.product_category_name)
    from raw.products p
    left join raw.category_translation t using (product_category_name)
    where p.product_category_name is not null and t.product_category_name is null

    union all
    select 'products: missing weight/dimensions',
           count(*)
    from raw.products
    where product_weight_g is null or product_length_cm is null

    union all
    select 'payments: zero value payments',
           count(*)
    from raw.order_payments
    where payment_value = 0

    union all
    select 'payments: type "not_defined"',
           count(*)
    from raw.order_payments
    where payment_type = 'not_defined'

    union all
    select 'payments: order total differs from items + freight by > R$1',
           count(*)
    from (
        select i.order_id, sum(i.price + i.freight_value) as items_total
        from raw.order_items i
        group by i.order_id
    ) i
    join (
        select order_id, sum(payment_value) as paid
        from raw.order_payments
        group by order_id
    ) p using (order_id)
    where abs(i.items_total - p.paid) > 1

    union all
    select 'geolocation: duplicate rows per zip prefix',
           count(*) - count(distinct geolocation_zip_code_prefix)
    from raw.geolocation

    union all
    select 'geolocation: points outside Brazil',
           count(*)
    from raw.geolocation
    where geolocation_lat not between -33.8 and 5.3
       or geolocation_lng not between -74.0 and -34.7

    union all
    select 'geolocation: city spelled more than one way (e.g. sao paulo / são paulo)',
           count(*)
    from (
        select geolocation_zip_code_prefix
        from raw.geolocation
        group by 1
        having count(distinct geolocation_city) > 1
    )
)

select * from checks
order by issues desc;
