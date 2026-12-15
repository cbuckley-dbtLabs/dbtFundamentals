{{ config(materialized='table') }}

with year_offsets as (

    select column1 as years_ago
    from values (0), (1), (2), (3), (4)

)

select cast(dateadd(year, -years_ago, date_trunc(year, current_date())) as date) as date_year
from year_offsets