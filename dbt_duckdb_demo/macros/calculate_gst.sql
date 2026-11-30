{% macro calculate_gst(column_name, rate=0.18) %}
    ROUND({{ column_name }} * {{ rate }}, 2)
{% endmacro %}