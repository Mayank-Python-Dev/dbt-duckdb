{{ config(materialized='table') }}

SELECT
    customer_id,
    COUNT(order_id) AS total_completed_orders,
    SUM(order_amount) AS total_revenue,
    MIN(order_date) AS first_order_date,
    MAX(order_date) AS latest_order_date
FROM {{ ref('stg_orders') }}
WHERE order_status = 'completed'
GROUP BY customer_id