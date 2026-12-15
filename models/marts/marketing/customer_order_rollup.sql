{{ config(materialized='view') }}

with orders as (

    select * from {{ ref('fct_orders') }}

)

select
    customer_id,
    min(order_date) as first_order_date,
    max(order_date) as most_recent_order_date,
    count(order_id) as total_orders,
    count(case when order_status = 'completed' then order_id end) as completed_orders,
    count(case when order_status = 'returned' then order_id end) as returned_orders,
    count(case when amount > 0 then order_id end) as successful_paid_orders,
    count(case when is_state_demo_order = 1 then order_id end) as state_demo_orders,
    count(case when is_delivered = 1 then order_id end) as delivered_orders,
    count(case when has_approved_refund = 1 then order_id end) as refunded_orders,
    sum(amount) as total_revenue,
    sum(net_amount) as total_net_revenue,
    sum(total_refund_amount) as total_refund_amount,
    sum(item_quantity) as total_items_ordered,
    {{ customer_segment_from_order_count('count(order_id)') }} as customer_segment
from orders
group by customer_id
