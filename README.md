# dbt + DuckDB ELT Pipeline Demo

A local, end-to-end **ELT transformation project** built with **dbt Core** and **DuckDB** using `uv`. This project serves as a zero-cost local sandbox that mirrors a production **Snowpipe + Snowflake** architecture—transforming raw files from a **Bronze (Source)** layer into a cleaned **Silver (Staging)** layer and business-ready **Gold (Marts)** tables.

---

## Quickstart & Essential Commands

All commands use `uv run` and `--profiles-dir .` so dbt reads the local `profiles.yml`:

```bash
# Install external dbt packages declared in packages.yml
uv run dbt deps --profiles-dir .

# Verify database connection and project config
uv run dbt debug --profiles-dir .

# Load static CSV lookup files from seeds/ into DuckDB
uv run dbt seed --profiles-dir .

# Capture SCD Type 2 historical changes in snapshots/
uv run dbt snapshot --profiles-dir .

# Run all models (staging + marts) in DAG order
uv run dbt run --profiles-dir .

# Run automated data quality tests
uv run dbt test --profiles-dir .

# Run seeds, snapshots, models, and tests together in dependency order
uv run dbt build --profiles-dir .

# Rebuild incremental models from scratch
uv run dbt run --full-refresh --profiles-dir .

# Generate and view the interactive documentation & lineage graph
uv run dbt docs generate --profiles-dir .
uv run dbt docs serve --profiles-dir .
```

### Querying DuckDB Directly from Python

```bash
uv run python -c "import duckdb; print(duckdb.connect('dev.duckdb').sql('SELECT * FROM fct_orders_enriched ORDER BY order_id'))"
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
* **Files:** `macros/calculate_gst.sql`, `packages.yml`, `models/marts/fct_orders_enriched.sql`, `models/marts/schema.yml`
* **Problem Solved:** Eliminates copy-pasted business logic across SQL models and leverages community-tested utilities for cross-database surrogate keys and expression assertions.
* **Key Concepts:**
  * **Custom Jinja Macros (`{% macro %}`):** Centralizes reusable SQL formulas like `calculate_gst('o.order_amount')` so rule changes happen in one file.
  * **`packages.yml` & `dbt deps`:** Installs `dbt-labs/dbt_utils` into `dbt_packages/`, unlocking `{{ dbt_utils.generate_surrogate_key(...) }}` (`NULL`-safe MD5 hashing) and `dbt_utils.expression_is_true` data quality assertions.

---

## Pattern Learning Roadmap

- [x] **Pattern 1:** Sources & Staging Views (Bronze → Silver)
- [x] **Pattern 2:** Marts Tables & Automated Data Quality Tests (Silver → Gold)
- [x] **Pattern 3:** Incremental Models (`merge` Strategy)
- [x] **Pattern 4:** Snapshots (SCD Type 2)
- [x] **Pattern 5:** Seeds & Star Schema Joins
- [x] **Pattern 6:** Custom Macros & Packages (`dbt_utils`)