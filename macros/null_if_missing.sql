{#- The raw dataset marks missing values with the literal string '?'. -#}
{% macro null_if_missing(column_name) -%}
    nullif(trim({{ column_name }}), '?')
{%- endmacro %}
