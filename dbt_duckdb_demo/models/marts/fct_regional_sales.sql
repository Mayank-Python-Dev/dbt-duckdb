{{ config(materialized='table') }}

SELECT
    COALESCE(c.region, 'Unknown') AS region,
    COUNT(DISTINCT m.customer_id) AS active_customers,
    SUM(m.total_orders) AS total_orders,
    SUM(m.total_revenue) AS total_revenue,
    ROUND(AVG(m.avg_order_value), 2) AS avg_customer_order_value
FROM {{ ref('int_customer_order_metrics') }} m
LEFT JOIN {{ ref('dim_customers') }} c
    ON m.customer_id = c.customer_id
    AND c.is_current = TRUE
GROUP BY COALESCE(c.region, 'Unknown')