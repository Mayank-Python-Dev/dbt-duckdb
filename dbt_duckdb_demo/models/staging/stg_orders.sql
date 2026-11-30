{{ config(materialized='view') }}

SELECT
    CAST(order_id AS INTEGER) AS order_id,
    CAST(customer_id AS INTEGER) AS customer_id,
    CAST(order_date AS DATE) AS order_date,
    LOWER(TRIM(status)) AS order_status,
    CAST(amount AS DOUBLE) AS order_amount,
    CAST(updated_at AS TIMESTAMP) AS updated_at
FROM {{ source('raw', 'raw_orders') }}