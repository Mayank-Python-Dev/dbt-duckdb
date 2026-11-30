{{ config(
    materialized='incremental',
    unique_key='order_id',
    incremental_strategy='merge'
) }}

SELECT
    order_id,
    customer_id,
    order_date,
    order_status,
    order_amount,
    updated_at
FROM {{ ref('stg_orders') }}

{% if is_incremental() %}
WHERE updated_at >= (SELECT COALESCE(MAX(updated_at), '1970-01-01') FROM {{ this }})
{% endif %}