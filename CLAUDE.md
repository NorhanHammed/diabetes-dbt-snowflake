# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

dbt Core project on Snowflake over the UCI "Diabetes 130-US Hospitals (1999-2008)" dataset (101,766 encounters, ~71,518 patients). Goal: patient follow-up / readmission analysis.

## Rules

- **Never open, print or edit `C:\Users\Norhan\.dbt\profiles.yml`** or any credentials. The user manages the `diabetes_followup` profile themselves.
- Always use the project venv's dbt (`.venv\Scripts\dbt.exe`), not the global `dbt`. The global Python has a beta dbt-core (1.12.0b3) without the Snowflake adapter.
- Ask before writing files when the user asks for a plan first.

## Commands (PowerShell, from the project root)

```powershell
.\.venv\Scripts\Activate.ps1                          # or call .\.venv\Scripts\dbt.exe directly
pip install -r requirements.txt                       # dbt-core 1.12.8, dbt-snowflake 1.12.6
dbt deps                                              # installs dbt_utils (pinned in package-lock.yml)
dbt debug                                             # config + Snowflake connection check
dbt seed                                              # load lookup CSVs
dbt build                                             # seeds, models and all tests
dbt build --select stg_diabetic_encounters            # one model + its tests
dbt test --select source:raw                          # source tests only
dbt test --select unique_stg_diabetic_encounters_encounter_id   # a single test by name
dbt show --inline "select ... from {{ ref('stg_diabetic_encounters') }}"   # ad-hoc read-only query
dbt parse                                             # offline YAML/Jinja check; watch for deprecation warnings
```

Seeds must exist before the staging model's `relationships` tests can pass, so after `dbt clean` run `dbt seed` (or `dbt build`) first.

## Architecture

**Raw layer (outside dbt).** `load_diabetes130.sql` is a Snowsight script that creates `HEALTH_WH`, `HEALTH_DB.RAW`, a stage, and `RAW_DIABETIC_DATA`: 50 VARCHAR columns (hyphens in the original names became underscores) plus `loaded_at`. The literal string `'?'` means missing. dbt never writes to this table.

**Source** (`models/staging/_sources.yml`): source `raw` → `HEALTH_DB.RAW.RAW_DIABETIC_DATA`. Tests run on the raw strings (accepted values for every categorical column, uniqueness of `encounter_id`). The 23 medication columns share one test list via a YAML anchor `&med_values` defined on `metformin`. Top-level custom YAML keys and a top-level `loaded_at_field` raise dbt deprecation warnings; keep both inside the structure as they are now.

**Staging** (`models/staging/stg_diabetic_encounters.sql`, view): one row per encounter.
- Every column passes through the `null_if_missing` macro (`macros/null_if_missing.sql` → `nullif(trim(col), '?')`).
- IDs and counts use `try_cast` (bad values become NULL instead of failing). Column lists are Jinja loops (`integer_columns`, `medication_columns`) at the top of the file.
- `diag_1..3` stay text (ICD-9 V/E codes).
- `'None'` in `max_glu_serum` / `a1c_result` is a real value ("test not done"), not missing data.
- Bands become numbers: `age_min`/`age_max` (upper bound exclusive), `age_mid` (estimated midpoint); `weight_min`/`weight_max`, where `>200` gives max NULL. Weight is NULL for ~97% of rows.
- Renames: `a1cresult` → `a1c_result`, `change` → `med_change`, `diabetesmed` → `diabetes_med`. Flags: `is_readmitted_30d` (`readmitted = '<30'`, the usual target), `is_readmitted_any`, `has_med_change`, `is_on_diabetes_med`.

**Seeds** (`seeds/`): `admission_type`, `discharge_disposition`, `admission_source`, split from `IDS_mapping.csv` (the original stays untouched as a reference). Cleaned: descriptions trimmed, literal `NULL` → `Unknown`, "critial" → "critical". Types are pinned in `seeds/_seeds.yml`. The staging model's `relationships` tests to these seeds are `severity: warn`.

**Schemas.** `dbt_project.yml` sets `+schema: staging` / `+schema: seeds`. dbt's default `generate_schema_name` prefixes them with the profile's schema (currently `RAW`), giving `HEALTH_DB.RAW_STAGING` and `HEALTH_DB.RAW_SEEDS`. There's no custom `generate_schema_name` macro.

## Expected values (for sanity checks)

101,766 rows = distinct encounters; 71,518 distinct patients; 11,357 readmitted within 30 days; 2,273 NULL race; 98,569 NULL weight; zero `'?'` left after staging.
