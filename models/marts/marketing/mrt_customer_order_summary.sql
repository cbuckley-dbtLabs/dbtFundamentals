with customers as (

    select * from {{ ref('stg_jaffle_shop__customers') }}

),

customer_orders as (

    select * from {{ ref('customer_order_rollup') }}

)

select
    customers.customer_id,
    customers.first_name,
    customers.last_name,
    customer_orders.first_order_date,
    customer_orders.most_recent_order_date,
    coalesce(customer_orders.total_orders, 0) as total_orders,
    coalesce(customer_orders.completed_orders, 0) as completed_orders,
    coalesce(customer_orders.returned_orders, 0) as returned_orders,
    coalesce(customer_orders.state_demo_orders, 0) as state_demo_orders,
    coalesce(customer_orders.delivered_orders, 0) as delivered_orders,
    coalesce(customer_orders.refunded_orders, 0) as refunded_orders,
    coalesce(customer_orders.total_revenue, 0) as total_revenue,
    coalesce(customer_orders.total_net_revenue, 0) as total_net_revenue,
    coalesce(customer_orders.total_refund_amount, 0) as total_refund_amount,
    coalesce(customer_orders.total_items_ordered, 0) as total_items_ordered,
    coalesce(customer_orders.total_revenue / nullif(customer_orders.successful_paid_orders, 0), 0) as average_order_value,
    coalesce(customer_orders.total_revenue, 0) as customer_lifetime_value,
    datediff('day', customer_orders.most_recent_order_date, current_date) as days_since_last_order,
    coalesce(customer_orders.total_orders, 0) > 1 as is_repeat_customer,
    coalesce(customer_orders.customer_segment, 'No Orders') as customer_segment
from customers
left join customer_orders on customers.customer_id = customer_orders.customer_id
