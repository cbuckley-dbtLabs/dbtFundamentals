select
    customer_id,
    order_date as second_order_date
from {{ ref('int_customer_order_history') }}
where order_number = 2
