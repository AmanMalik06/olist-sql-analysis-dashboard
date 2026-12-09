-- Load the raw Olist CSVs into a `raw` schema, untouched.
-- Run from the repo root (paths are relative). Data comes from scripts/download_data.py
--
-- I read the zip code columns as text on purpose. The customers/sellers files
-- store them as numbers so "01037" turns into 1037, while the geolocation
-- file keeps the leading zero. Fixed in staging.

create schema if not exists raw;

create or replace table raw.orders as
select * from read_csv('data/raw/olist_orders_dataset.csv', header = true, auto_detect = true);

create or replace table raw.order_items as
select * from read_csv('data/raw/olist_order_items_dataset.csv', header = true, auto_detect = true);

create or replace table raw.order_payments as
select * from read_csv('data/raw/olist_order_payments_dataset.csv', header = true, auto_detect = true);

-- review comments have line breaks and quotes inside them
create or replace table raw.order_reviews as
select * from read_csv('data/raw/olist_order_reviews_dataset.csv', header = true, auto_detect = true,
                       quote = '"', escape = '"');

create or replace table raw.customers as
select * from read_csv('data/raw/olist_customers_dataset.csv', header = true, auto_detect = true,
                       types = {'customer_zip_code_prefix': 'VARCHAR'});

create or replace table raw.sellers as
select * from read_csv('data/raw/olist_sellers_dataset.csv', header = true, auto_detect = true,
                       types = {'seller_zip_code_prefix': 'VARCHAR'});

create or replace table raw.products as
select * from read_csv('data/raw/olist_products_dataset.csv', header = true, auto_detect = true);

create or replace table raw.geolocation as
select * from read_csv('data/raw/olist_geolocation_dataset.csv', header = true, auto_detect = true,
                       types = {'geolocation_zip_code_prefix': 'VARCHAR'});

create or replace table raw.category_translation as
select * from read_csv('data/raw/product_category_name_translation.csv', header = true, auto_detect = true);
