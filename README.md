# dbt + DuckDB ELT Pipeline Demo

A local, end-to-end **ELT transformation project** built with **dbt Core** and **DuckDB** using `uv`. This project serves as a zero-cost local sandbox that mirrors a production **Snowpipe + Snowflake** architecture—transforming raw files from a **Bronze (Source)** layer into a cleaned **Silver (Staging)** layer and business-ready **Gold (Marts)** tables, complete with automated testing, schema contracts, lifecycle hooks, and downstream exposure lineage.

---

## Quickstart & Essential Commands

All commands use `uv run` and `--profiles-dir .` so dbt reads the local `profiles.yml`:

```bash
# Install external dbt packages declared in packages.yml
uv run dbt deps --profiles-dir .

# Verify database connection and project config
uv run dbt debug --profiles-dir .

# Check upstream raw source freshness SLAs
uv run dbt source freshness --profiles-dir .

# Load static CSV lookup files from seeds/ into DuckDB
uv run dbt seed --profiles-dir .

# Capture SCD Type 2 historical changes in snapshots/
uv run dbt snapshot --profiles-dir .

# Run all models (staging + intermediate + marts) and trigger lifecycle hooks
uv run dbt run --profiles-dir .

# Run all automated data quality tests (generic + singular)
uv run dbt test --profiles-dir .

# Run only singular or only generic tests
uv run dbt test --select test_type:singular --profiles-dir .
uv run dbt test --select test_type:generic --profiles-dir .

# Run seeds, snapshots, models, and tests together in dependency order
uv run dbt build --profiles-dir .

# Build and test only upstream dependencies feeding a specific dashboard exposure
uv run dbt build --select +exposure:executive_sales_dashboard --profiles-dir .

# Rebuild incremental models from scratch
uv run dbt run --full-refresh --profiles-dir .

# Generate and view the interactive documentation & lineage graph
uv run dbt docs generate --profiles-dir .
uv run dbt docs serve --profiles-dir .
```

### Querying DuckDB Directly from Python

```bash
uv run python -c "import duckdb; con = duckdb.connect('dev.duckdb'); print(con.sql('SELECT * FROM fct_regional_sales ORDER BY total_revenue DESC')); print(con.sql('SELECT * FROM dbt_audit_log ORDER BY logged_at DESC LIMIT 10'))"
```

---

## Implemented dbt Patterns

### Pattern 1: Sources & Staging Layer (Bronze → Silver)
* **Files:** `models/staging/sources.yml`, `models/staging/stg_orders.sql`
* **Problem Solved:** Decouples raw file paths/table names from transformation SQL and standardizes messy raw types in one place.
* **Key Concepts:**
  * **`{{ source('raw', 'raw_orders') }}`:** Registers external data in YAML so lineage tracks all the way back to raw files. In DuckDB, `meta.external_location: "data/{name}.csv"` queries CSV files directly.
  * **`materialized='view'`:** Staging models perform lightweight cleaning (type casting, `LOWER(TRIM(...))`, column renaming) as views without duplicating storage.

### Pattern 2: Marts Layer & Automated Testing (Silver → Gold)
* **Files:** `models/marts/fct_customer_orders.sql`, `models/marts/schema.yml`
* **Problem Solved:** Builds business-ready analytical tables in the exact dependency order while preventing silent data quality bugs.
* **Key Concepts:**
  * **`{{ ref('stg_orders') }}`:** Links models together so dbt automatically builds the Directed Acyclic Graph (DAG) and executes upstream models first.
  * **`materialized='table'`:** Persists aggregated metrics as physical tables for fast downstream querying.
  * **Generic Schema Tests (`unique`, `not_null`):** Compiles assertions into SQL queries that fail the build if broken rows are found.

### Pattern 3: Incremental Models (`merge` Strategy)
* **File:** `models/marts/fct_orders.sql`
* **Problem Solved:** Processes continuous micro-batch file drops (such as Snowpipe ingestion) by upserting only new or updated rows instead of rebuilding entire tables from scratch.
* **Key Concepts:**
  * **`materialized='incremental'` + `incremental_strategy='merge'` + `unique_key='order_id'`:** Compiles into a native `MERGE INTO` statement that updates existing records in place and inserts new ones.
  * **`{% if is_incremental() %}` & `{{ this }}`:** Filters incoming staging rows against `MAX(updated_at)` in the existing target table on subsequent runs, while loading full history on initial runs or `--full-refresh`.

### Pattern 4: Snapshots (SCD Type 2)
* **File:** `snapshots/snap_customers.sql`
* **Problem Solved:** Preserves historical dimension states when attributes change over time (e.g., a customer relocating cities) instead of overwriting past records.
* **Key Concepts:**
  * **`dbt snapshot` & `strategy='timestamp'`:** Monitors `updated_at` in `raw_customers`. When a record changes, dbt expires the old row and inserts a new active row.
  * **Metadata Columns (`dbt_valid_from`, `dbt_valid_to`, `dbt_scd_id`):** Active records have `dbt_valid_to IS NULL`, while historical records carry exact validity windows for point-in-time joins.

### Pattern 5: Seeds & Star Schema Joins
* **Files:** `seeds/city_regions.csv`, `models/marts/dim_customers.sql`, `models/marts/fct_orders_enriched.sql`, `models/marts/schema.yml`
* **Problem Solved:** Replaces hardcoded SQL lookup mappings with version-controlled CSVs and links fact tables to SCD Type 2 dimensions using point-in-time historical joins.
* **Key Concepts:**
  * **`dbt seed` & `{{ ref('city_regions') }}`:** Loads static reference CSVs into the warehouse as queryable tables.
  * **Surrogate Keys & Point-in-Time Joins:** Exposes `dbt_scd_id AS customer_sk` in `dim_customers` and joins `fct_orders` on `order_date` within `[dbt_valid_from, dbt_valid_to)` so historical orders preserve the customer's city and region at the time of purchase.
  * **Referential Integrity (`relationships` test):** Enforces foreign-key validity between `fct_orders_enriched.customer_sk` and `dim_customers.customer_sk`.

### Pattern 6: Custom Macros & Packages (`dbt_utils`)
* **Files:** `macros/calculate_gst.sql`, `packages.yml`, `models/marts/fct_orders_enriched_macro.sql`, `models/marts/schema.yml`
* **Problem Solved:** Eliminates copy-pasted business logic across SQL models and leverages community-tested utilities for cross-database surrogate keys and expression assertions.
* **Key Concepts:**
  * **Custom Jinja Macros (`{% macro %}`):** Centralizes reusable SQL formulas like `calculate_gst('o.order_amount')` so rule changes happen in one file.
  * **`packages.yml` & `dbt deps`:** Installs `dbt-labs/dbt_utils` into `dbt_packages/`, unlocking `{{ dbt_utils.generate_surrogate_key(...) }}` (`NULL`-safe MD5 hashing) and `dbt_utils.expression_is_true` data quality assertions.

### Pattern 7: Singular & Custom Generic Tests
* **Files:** `tests/assert_valid_gst_total.sql`, `tests/assert_single_active_customer.sql`, `tests/generic/test_not_negative.sql`, `models/marts/schema.yml`
* **Problem Solved:** Enforces multi-column math reconciliation, SCD Type 2 row uniqueness, reusable domain assertions, and non-blocking warning alerts.
* **Key Concepts:**
  * **Singular Tests (`tests/*.sql`):** Standalone SQL assertions returning failing rows (0 rows = pass), catching multi-column GST rounding drift and duplicate `is_current = TRUE` customer records.
  * **Custom Generic Tests (`{% test not_negative %}`):** Parameterized Jinja test blocks in `tests/generic/` applied across multiple models in `schema.yml`.
  * **Warning Severities (`severity: warn`):** Flags unmapped `'Unknown'` regions in `dim_customers` as non-blocking warnings so downstream builds still complete.

### Pattern 8: Ephemeral Models (Intermediate Layer)
* **Files:** `models/intermediate/int_customer_order_metrics.sql`, `models/marts/fct_customer_orders.sql`, `models/marts/fct_regional_sales.sql`
* **Problem Solved:** Shares reusable intermediate aggregations across multiple mart tables without creating extra views or tables in the warehouse.
* **Key Concepts:**
  * **`materialized='ephemeral'`:** Compiles the intermediate model directly into downstream queries as a Common Table Expression (`WITH __dbt__cte__... AS (...)`) at runtime.
  * **DRY Lineage (`{{ ref('int_customer_order_metrics') }}`):** Keeps business logic centralized in `models/intermediate/` while keeping the database schema clean for analysts.

### Pattern 9: Source Freshness & Model Contracts
* **Files:** `models/staging/sources.yml`, `models/marts/fct_regional_sales.sql`, `models/marts/schema.yml`
* **Problem Solved:** Detects stale upstream ingestion feeds before building models and prevents accidental column renames or data-type drift from breaking downstream BI dashboards.
* **Key Concepts:**
  * **`dbt source freshness` (`loaded_at_field`, `warn_after`, `error_after`):** Evaluates `MAX(updated_at)` in raw sources against configured SLAs and outputs status telemetry to `target/sources.json`.
  * **Model Contracts (`contract: {enforced: true}`):** Enforces strict column-name and `data_type` (`varchar`, `bigint`, `double`) validation at build time before replacing target tables.

### Pattern 10: Hooks & Exposures
* **Files:** `dbt_project.yml`, `models/marts/exposures.yml`
* **Problem Solved:** Automates database audit logging/permissions around model execution and extends DAG lineage visibility to external BI dashboards and apps.
* **Key Concepts:**
  * **Lifecycle Hooks (`on-run-start`, `+post-hook`, `on-run-end`):** Executes SQL automatically before and after model builds to maintain `dbt_audit_log` with `{{ invocation_id }}` and `{{ this }}`.
  * **Exposures (`exposures.yml` & `+exposure:`):** Registers downstream consumers (`executive_sales_dashboard`, `gst_invoice_streamlit_app`) in the DAG for impact analysis and targeted subgraph builds.

---

## Pattern Learning Roadmap

- [x] **Pattern 1:** Sources & Staging Views (Bronze → Silver)
- [x] **Pattern 2:** Marts Tables & Automated Data Quality Tests (Silver → Gold)
- [x] **Pattern 3:** Incremental Models (`merge` Strategy)
- [x] **Pattern 4:** Snapshots (SCD Type 2)
- [x] **Pattern 5:** Seeds & Star Schema Joins
- [x] **Pattern 6:** Custom Macros & Packages (`dbt_utils`)
- [x] **Pattern 7:** Singular & Custom Generic Tests
- [x] **Pattern 8:** Ephemeral Models (Intermediate Layer)
- [x] **Pattern 9:** Source Freshness & Model Contracts
- [x] **Pattern 10:** Hooks & Exposures