select
    count(*) as year_count,
    min(date_year) as earliest_year,
    max(date_year) as latest_year,
    count(case when date_year != date_trunc(year, date_year) then 1 end) as non_year_start_count
from {{ ref('time_spine_yearly') }}
having year_count != 5
    or earliest_year != dateadd(year, -4, date_trunc(year, current_date()))
    or latest_year != date_trunc(year, current_date())
    or non_year_start_count != 0
