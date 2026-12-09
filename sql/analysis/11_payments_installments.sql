-- Payment behaviour. Paying in installments ("parcelado") is huge in Brazil,
-- so: how many installments do people pick at different basket sizes?

select
    main_payment_type,
    case
        when order_value < 50   then '1. < R$50'
        when order_value < 100  then '2. R$50-100'
        when order_value < 200  then '3. R$100-200'
        when order_value < 500  then '4. R$200-500'
        else                         '5. R$500+'
    end                                                    as basket_size,
    count(*)                                               as orders,
    round(avg(installments), 2)                            as avg_installments,
    round(100.0 * avg((installments > 1)::int), 1)         as pct_paid_in_installments
from mart.fct_orders
where status not in ('canceled', 'unavailable')
  and main_payment_type is not null
  and order_value is not null
group by all
order by main_payment_type, basket_size;
