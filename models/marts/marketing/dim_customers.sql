with customers as (

    select * from {{ ref('stg_jaffle_shop__customers') }}

),

customer_orders as (

    select * from {{ ref('customer_order_rollup') }}

),

order_history as (

    select * from {{ ref('int_customer_order_history') }}

),

order_gaps as (

    select
        customer_id,
        round(avg(days_since_previous_order), 1) as avg_days_between_orders
    from order_history
    where days_since_previous_order is not null
    group by customer_id

)

select
    customers.customer_id,
    customers.first_name,
    customers.last_name,
    customer_orders.first_order_date,
    customer_orders.most_recent_order_date,
    customer_orders.total_revenue as lifetime_value,
    order_gaps.avg_days_between_orders,
    coalesce(customer_orders.total_net_revenue, 0) as lifetime_net_value,
    coalesce(customer_orders.total_refund_amount, 0) as lifetime_refund_amount,
    coalesce(customer_orders.state_demo_orders, 0) as state_demo_order_count,
    coalesce(customer_orders.total_orders, 0) as number_of_orders,
    datediff('day', customer_orders.most_recent_order_date, current_date) as days_since_last_order,
    coalesce(customer_orders.customer_segment, 'No Orders') as customer_segment
from customers
left join customer_orders on customers.customer_id = customer_orders.customer_id
left join order_gaps on customers.customer_id = order_gaps.customer_id
