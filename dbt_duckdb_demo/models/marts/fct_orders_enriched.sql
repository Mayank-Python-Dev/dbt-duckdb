{{ config(materialized='table') }}

SELECT
    o.order_id,
    d.customer_sk,
    o.customer_id,
    d.customer_name,
    d.city AS customer_city_at_order,
    d.region AS customer_region_at_order,
    o.order_date,
    o.order_status,
    o.order_amount
FROM {{ ref('fct_orders') }} o
LEFT JOIN {{ ref('dim_customers') }} d
    ON o.customer_id = d.customer_id
    AND o.order_date >= CAST(d.dbt_valid_from AS DATE)
    AND o.order_date < COALESCE(CAST(d.dbt_valid_to AS DATE), DATE '9999-12-31')