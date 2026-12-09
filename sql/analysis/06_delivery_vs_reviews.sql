-- The main question I wanted to answer: how much does a late delivery hurt the review?
-- Bucket orders by how many days early/late they arrived vs the promised date.

select
    case
        when days_vs_estimate <= -15 then '1. 15+ days early'
        when days_vs_estimate <= -8  then '2. 8-14 days early'
        when days_vs_estimate <= -1  then '3. 1-7 days early'
        when days_vs_estimate = 0    then '4. on the day'
        when days_vs_estimate <= 3   then '5. 1-3 days late'
        when days_vs_estimate <= 7   then '6. 4-7 days late'
        when days_vs_estimate <= 14  then '7. 8-14 days late'
        else                              '8. 15+ days late'
    end                                                        as arrival_bucket,
    count(*)                                                   as orders,
    round(avg(review_score), 2)                                as avg_review,
    round(100.0 * avg((review_score = 1)::int), 1)             as pct_one_star,
    round(100.0 * avg((review_score >= 4)::int), 1)            as pct_4_or_5_stars,
    round(100.0 * avg(has_comment::int), 1)                    as pct_left_comment
from mart.fct_orders
where days_vs_estimate is not null
  and review_score is not null
group by 1
order by 1;
