{% snapshot snap_customers %}

{{
    config(
        target_schema='main',
        unique_key='customer_id',
        strategy='timestamp',
        updated_at='updated_at'
    )
}}

SELECT
    CAST(customer_id AS INTEGER) AS customer_id,
    customer_name,
    city,
    CAST(updated_at AS TIMESTAMP) AS updated_at
FROM {{ source('raw', 'raw_customers') }}

{% endsnapshot %}