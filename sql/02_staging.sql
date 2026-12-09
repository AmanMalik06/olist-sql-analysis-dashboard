-- Cleaned versions of the raw tables. Everything downstream reads from `stg`.
-- Decisions I made here are listed in the README (section "Cleaning decisions").

create schema if not exists stg;

-- Geolocation: ~1M rows for ~19k zip prefixes, some points are outside Brazil.
-- Keep one point per prefix (median lat/lng of the in-bounds points).
create or replace table stg.zip_geo as
select
    lpad(geolocation_zip_code_prefix, 5, '0')  as zip_prefix,
    median(geolocation_lat)                    as lat,
    median(geolocation_lng)                    as lng,
    mode(geolocation_state)                    as state
from raw.geolocation
where geolocation_lat between -33.8 and 5.3
  and geolocation_lng between -74.0 and -34.7
group by 1;


create or replace table stg.customers as
select
    customer_id,                                   -- one per order (!)
    customer_unique_id,                            -- the actual person
    lpad(customer_zip_code_prefix, 5, '0') as zip_prefix,
    customer_city                          as city,
    upper(trim(customer_state))            as state
from raw.customers;


create or replace table stg.sellers as
select
    seller_id,
    lpad(seller_zip_code_prefix, 5, '0') as zip_prefix,
    seller_city                          as city,
    upper(trim(seller_state))            as state
from raw.sellers;


-- Two Portuguese categories are missing from the translation file, so I map them by hand.
-- Products with no category at all become 'unknown' instead of disappearing from group bys.
create or replace table stg.products as
select
    p.product_id,
    coalesce(
        t.product_category_name_english,
        case p.product_category_name
            when 'pc_gamer' then 'pc_gamer'
            when 'portateis_cozinha_e_preparadores_de_alimentos' then 'small_kitchen_appliances'
        end,
        'unknown'
    )                           as category,
    p.product_photos_qty        as photos,
    p.product_weight_g          as weight_g,
    p.product_length_cm * p.product_height_cm * p.product_width_cm as volume_cm3
from raw.products p
left join raw.category_translation t using (product_category_name);


create or replace table stg.orders as
select
    order_id,
    customer_id,
    order_status                         as status,
    order_purchase_timestamp             as purchased_at,
    order_approved_at                    as approved_at,
    -- 166 orders have a carrier date before the purchase date, which can't happen.
    -- I null those out rather than guess.
    case when order_delivered_carrier_date >= order_purchase_timestamp
         then order_delivered_carrier_date end as shipped_at,
    order_delivered_customer_date        as delivered_at,
    order_estimated_delivery_date        as estimated_delivery_at,
    date_trunc('month', order_purchase_timestamp)::date as purchase_month
from raw.orders;


create or replace table stg.order_items as
select
    order_id,
    order_item_id,
    product_id,
    seller_id,
    price,
    freight_value
from raw.order_items;


-- Payments: an order can be split across several payment rows (e.g. card + voucher).
-- Roll up to one row per order, and keep the "main" method (the one that paid the most).
create or replace table stg.order_payments as
select
    order_id,
    sum(payment_value)                              as amount_paid,
    arg_max(payment_type, payment_value)            as main_payment_type,
    max(payment_installments)                       as installments,
    count(*)                                        as payment_rows
from raw.order_payments
where payment_type <> 'not_defined'
group by order_id;


-- Reviews: 547 orders have more than one review. Keep the latest answered one.
create or replace table stg.order_reviews as
select
    order_id,
    review_score,
    review_comment_message is not null as has_comment,
    review_creation_date               as reviewed_at
from raw.order_reviews
qualify row_number() over (
    partition by order_id
    order by review_answer_timestamp desc, review_creation_date desc
) = 1;
