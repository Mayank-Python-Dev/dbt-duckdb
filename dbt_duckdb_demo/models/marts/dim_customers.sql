{{ config(materialized='table') }}

SELECT
    s.dbt_scd_id AS customer_sk,
    s.customer_id,
    s.customer_name,
    s.city,
    COALESCE(r.state, 'Unknown') AS state,
    COALESCE(r.region, 'Unknown') AS region,
    s.dbt_valid_from,
    s.dbt_valid_to,
    (s.dbt_valid_to IS NULL) AS is_current
FROM {{ ref('snap_customers') }} s
LEFT JOIN {{ ref('city_regions') }} r
    ON LOWER(TRIM(s.city)) = LOWER(TRIM(r.city))