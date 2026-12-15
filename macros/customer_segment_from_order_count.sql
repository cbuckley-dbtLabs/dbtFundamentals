{% macro customer_segment_from_order_count(order_count) -%}
    case
        when coalesce({{ order_count }}, 0) = 0 then 'No Orders'
        when {{ order_count }} = 1 then 'New'
        when {{ order_count }} <= 4 then 'Repeat'
        else 'Loyal'
    end
{%- endmacro %}
