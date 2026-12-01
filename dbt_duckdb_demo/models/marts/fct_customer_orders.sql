{{ config(materialized='table') }}

SELECT
    customer_id,
    total_orders,
    total_revenue,
    avg_order_value
FROM {{ ref('int_customer_order_metrics') }}