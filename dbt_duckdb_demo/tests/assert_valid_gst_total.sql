SELECT
    order_id,
    order_amount,
    gst_amount,
    total_amount_with_gst
FROM {{ ref('fct_orders_enriched_macro') }}
WHERE ABS((order_amount + gst_amount) - total_amount_with_gst) > 0.01