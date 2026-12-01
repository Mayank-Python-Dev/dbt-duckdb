{{ config(materialized='table') }}

SELECT
    CAST(COALESCE(c.region, 'Unknown') AS VARCHAR) AS region,
    CAST(COUNT(DISTINCT m.customer_id) AS BIGINT) AS active_customers,
    CAST(SUM(m.total_orders) AS BIGINT) AS total_orders,
    CAST(ROUND(SUM(m.total_revenue), 2) AS DOUBLE) AS total_revenue,
    CAST(ROUND(AVG(m.avg_order_value), 2) AS DOUBLE) AS avg_customer_order_value
FROM {{ ref('int_customer_order_metrics') }} m
LEFT JOIN {{ ref('dim_customers') }} c
    ON m.customer_id = c.customer_id
    AND c.is_current = TRUE
GROUP BY COALESCE(c.region, 'Unknown')