# Diabetes Patients Follow-up: dbt + Snowflake

A dbt Core project that turns the raw **Diabetes 130-US Hospitals (1999–2008)** dataset into tested, analysis-ready tables for studying **30-day hospital readmission** of diabetic patients.

**Stack:** Snowflake · dbt Core 1.12 · dbt-snowflake · dbt_utils

## Dataset

[Diabetes 130-US Hospitals for years 1999–2008](https://archive.ics.uci.edu/dataset/296/diabetes+130-us+hospitals+for+years+1999-2008), UCI Machine Learning Repository. Strack et al., *"Impact of HbA1c Measurement on Hospital Readmission Rates"*, BioMed Research International, 2014. Licensed CC BY 4.0.

- 101,766 hospital encounters of 71,518 patients
- 50 columns: demographics, admission and discharge details, lab results, ICD-9 diagnoses, 23 diabetes medications and the readmission outcome (`NO`, `>30`, `<30` days)
- Missing values are stored as the literal string `?`

## Architecture

```mermaid
flowchart LR
    csv[diabetic_data.csv] -->|load_diabetes130.sql<br/>COPY INTO| raw[(RAW.RAW_DIABETIC_DATA<br/>all VARCHAR)]
    ids[IDS_mapping.csv] -->|split + cleaned| seeds[seeds:<br/>admission_type<br/>discharge_disposition<br/>admission_source]
    raw --> stg[stg_diabetic_encounters<br/>view]
    stg --> int[int_encounters_enriched<br/>view]
    seeds --> int
    int --> fct[fct_encounters<br/>table]
```

| Layer | Model | What it does |
|---|---|---|
| Raw | `RAW_DIABETIC_DATA` | The CSV loaded as-is (all VARCHAR) by [load_diabetes130.sql](load_diabetes130.sql). Outside dbt. |
| Seeds | `admission_type`, `discharge_disposition`, `admission_source` | Three lookup tables split from the single `IDS_mapping.csv`. Descriptions are trimmed, `NULL` labels become `Unknown` and typos are fixed. |
| Staging | `stg_diabetic_encounters` | `?` becomes NULL, columns are cast to proper types, age and weight bands like `[70-80)` become numeric min/max/mid columns, and boolean flags are added. |
| Intermediate | `int_encounters_enriched` | Joins the seed descriptions and derives readmission eligibility, total prior visits, medication counts and each patient's encounter sequence. |
| Marts | `fct_encounters` | One row per encounter, a narrow table ready for readmission analysis. |

## Design decisions

- **Missing vs. "not measured."** `?` is turned into NULL, but `'None'` in the A1C and glucose results is kept, because it means the test was not done. That fact is analytically meaningful in the original study.
- **Age bands stay bands.** The dataset only has 10-year bands. Staging keeps the original text and adds `age_min`, `age_max` (exclusive) and `age_mid`, an estimated midpoint for calculations that need one number.
- **ICD-9 codes stay text.** Codes such as `V57` and `E888` aren't numeric.
- **Readmission eligibility is a flag, not a filter.** Encounters that ended in death or hospice can't be readmitted. `is_eligible_for_readmission` marks them so analyses can exclude them, and no rows are dropped.
- **No dates in the data.** `encounter_id` order is used as a stand-in for time when finding a patient's first encounter.
- **Defensive casting.** `try_cast` turns an unexpected value into NULL instead of failing the build, and tests catch it.
- **One list, used everywhere.** The 23 medication columns are defined once as a project variable and looped over with Jinja.

## Data quality

79 dbt tests cover the pipeline:

- **Source:** accepted values for every categorical column (race, gender, age bands, lab results, all 23 medications, readmission), plus uniqueness and not-null on `encounter_id`
- **Staging:** unique and not-null keys, numeric age range, and referential integrity of the three admission/discharge ids against the seeds
- **Intermediate and marts:** row counts must equal staging (joins can't drop or add rows), counts must stay in range, and key flags must be non-null

Verified results of the staging layer:

| Check | Result |
|---|---|
| Rows / distinct encounters | 101,766 / 101,766 |
| Distinct patients | 71,518 |
| `?` values left after staging | 0 |
| Age and weight bands converted to numbers | 100% |
| Encounters with no weight recorded | 98,569 (~97%) |
| Readmitted within 30 days | 11,357 (~11.2%) |

## Project status

- ✅ Raw load, seeds, source tests and the staging model are built and tested in Snowflake (58 tests passing).
- 🚧 The intermediate model and `fct_encounters` are written and pass `dbt parse`, but haven't been built against Snowflake yet.
- 🛠️ A Claude Code skill, [build-and-verify](.claude/skills/build-and-verify/SKILL.md), builds everything and checks the mart against the dataset's known counts (101,766 encounters, 71,518 patients, 11,357 readmitted within 30 days).
- Planned: a patient-level dimension, readmission-rate summaries and a dashboard.

## Running it yourself

1. Load the raw data into Snowflake by running [load_diabetes130.sql](load_diabetes130.sql) section by section in a Snowsight worksheet. It creates `HEALTH_WH`, `HEALTH_DB.RAW` and the raw table, and loads the CSV from a stage.
2. Create a Python environment and install dbt:
   ```powershell
   python -m venv .venv
   .\.venv\Scripts\Activate.ps1        # macOS/Linux: source .venv/bin/activate
   pip install -r requirements.txt
   ```
3. Add a `diabetes_followup` profile to `~/.dbt/profiles.yml`:
   ```yaml
   diabetes_followup:
     target: dev
     outputs:
       dev:
         type: snowflake
         account: <account_identifier>
         user: <user>
         password: "{{ env_var('SNOWFLAKE_PASSWORD') }}"
         role: <role_with_access_to_HEALTH_DB>
         database: HEALTH_DB
         warehouse: HEALTH_WH
         schema: DBT_DEV
         threads: 4
   ```
4. Build:
   ```powershell
   dbt deps     # installs dbt_utils
   dbt debug    # checks the connection
   dbt build    # seeds, models and all tests
   ```

Models are created in `<profile schema>_STAGING`, `_INTERMEDIATE`, `_MARTS` and `_SEEDS`, for example `DBT_DEV_MARTS.FCT_ENCOUNTERS`.

## Project structure

```
├── load_diabetes130.sql        # Snowflake setup + raw load (run once, outside dbt)
├── IDS_mapping.csv             # original lookup file from the dataset
├── dbt_project.yml             # configs and shared vars
├── macros/null_if_missing.sql  # '?' → NULL
├── models/
│   ├── staging/                # source definition + stg_diabetic_encounters
│   ├── intermediate/           # int_encounters_enriched
│   └── marts/                  # fct_encounters
└── seeds/                      # three lookup tables + column types and tests
```
