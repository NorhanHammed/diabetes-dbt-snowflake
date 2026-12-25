-- ============================================================
-- Diabetes 130-US Hospitals (1999-2008) -> Snowflake RAW layer
-- Source: UCI ML Repository (Strack et al., 2014), CC BY 4.0
-- Run section by section in a Snowsight worksheet.
-- Change HEALTH_DB / HEALTH_WH below if you prefer other names.
-- ============================================================

-- ---------- 1. Warehouse, database, schema ----------
USE ROLE SYSADMIN;

CREATE WAREHOUSE IF NOT EXISTS HEALTH_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND   = 60          -- seconds idle before it stops billing
  AUTO_RESUME    = TRUE
  INITIALLY_SUSPENDED = TRUE;

USE WAREHOUSE HEALTH_WH;

CREATE DATABASE IF NOT EXISTS HEALTH_DB;
CREATE SCHEMA   IF NOT EXISTS HEALTH_DB.RAW;
USE SCHEMA HEALTH_DB.RAW;

-- ---------- 2. File format and internal stage ----------
CREATE OR REPLACE FILE FORMAT diabetes_csv_ff
  TYPE = CSV
  FIELD_DELIMITER = ','
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  ERROR_ON_COLUMN_COUNT_MISMATCH = TRUE;

CREATE STAGE IF NOT EXISTS diabetes_stage
  FILE_FORMAT = diabetes_csv_ff;

-- ---------- 3. Raw table (everything VARCHAR; dbt casts later) ----------
-- Hyphens in the original column names become underscores.
CREATE OR REPLACE TABLE raw_diabetic_data (
  encounter_id               VARCHAR,
  patient_nbr                VARCHAR,
  race                       VARCHAR,
  gender                     VARCHAR,
  age                        VARCHAR,
  weight                     VARCHAR,
  admission_type_id          VARCHAR,
  discharge_disposition_id   VARCHAR,
  admission_source_id        VARCHAR,
  time_in_hospital           VARCHAR,
  payer_code                 VARCHAR,
  medical_specialty          VARCHAR,
  num_lab_procedures         VARCHAR,
  num_procedures             VARCHAR,
  num_medications            VARCHAR,
  number_outpatient          VARCHAR,
  number_emergency           VARCHAR,
  number_inpatient           VARCHAR,
  diag_1                     VARCHAR,
  diag_2                     VARCHAR,
  diag_3                     VARCHAR,
  number_diagnoses           VARCHAR,
  max_glu_serum              VARCHAR,
  a1cresult                  VARCHAR,
  metformin                  VARCHAR,
  repaglinide                VARCHAR,
  nateglinide                VARCHAR,
  chlorpropamide             VARCHAR,
  glimepiride                VARCHAR,
  acetohexamide              VARCHAR,
  glipizide                  VARCHAR,
  glyburide                  VARCHAR,
  tolbutamide                VARCHAR,
  pioglitazone               VARCHAR,
  rosiglitazone              VARCHAR,
  acarbose                   VARCHAR,
  miglitol                   VARCHAR,
  troglitazone               VARCHAR,
  tolazamide                 VARCHAR,
  examide                    VARCHAR,
  citoglipton                VARCHAR,
  insulin                    VARCHAR,
  glyburide_metformin        VARCHAR,
  glipizide_metformin        VARCHAR,
  glimepiride_pioglitazone   VARCHAR,
  metformin_rosiglitazone    VARCHAR,
  metformin_pioglitazone     VARCHAR,
  change                     VARCHAR,
  diabetesmed                VARCHAR,
  readmitted                 VARCHAR,
  loaded_at                  TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

-- ---------- 4. Upload the file to the stage ----------
-- Option A (UI): Snowsight > Data > Databases > HEALTH_DB > RAW > Stages
--                > DIABETES_STAGE > "+ Files" > choose diabetic_data.csv
-- Option B (SnowSQL / Snowflake CLI, run on your machine, not in a worksheet):
--   PUT file:///full/path/to/diabetic_data.csv @HEALTH_DB.RAW.diabetes_stage AUTO_COMPRESS=FALSE;
--   (Windows: PUT file://C:/path/to/diabetic_data.csv @... )

LIST @diabetes_stage;   -- confirm the file is there

-- ---------- 5. Load ----------
COPY INTO raw_diabetic_data (
  encounter_id, patient_nbr, race, gender, age, weight,
  admission_type_id, discharge_disposition_id, admission_source_id,
  time_in_hospital, payer_code, medical_specialty,
  num_lab_procedures, num_procedures, num_medications,
  number_outpatient, number_emergency, number_inpatient,
  diag_1, diag_2, diag_3, number_diagnoses,
  max_glu_serum, a1cresult,
  metformin, repaglinide, nateglinide, chlorpropamide, glimepiride,
  acetohexamide, glipizide, glyburide, tolbutamide, pioglitazone,
  rosiglitazone, acarbose, miglitol, troglitazone, tolazamide,
  examide, citoglipton, insulin,
  glyburide_metformin, glipizide_metformin, glimepiride_pioglitazone,
  metformin_rosiglitazone, metformin_pioglitazone,
  change, diabetesmed, readmitted
)
FROM @diabetes_stage
PATTERN = '.*diabetic_data\\.csv.*'
ON_ERROR = ABORT_STATEMENT;

-- To reload from scratch: TRUNCATE TABLE raw_diabetic_data; then re-run COPY INTO.

-- ---------- 6. Validate ----------
SELECT COUNT(*)                          AS row_count,          -- expect 101766
       COUNT(DISTINCT encounter_id)      AS distinct_encounters, -- expect 101766
       COUNT(DISTINCT patient_nbr)       AS distinct_patients    -- expect ~71518
FROM raw_diabetic_data;

SELECT readmitted, COUNT(*) AS n
FROM raw_diabetic_data
GROUP BY 1 ORDER BY 2 DESC;              -- values: NO, >30, <30

-- Missing values in this dataset are the literal string '?'
SELECT
  COUNT_IF(weight    = '?') AS weight_missing,     -- very high share
  COUNT_IF(race      = '?') AS race_missing,
  COUNT_IF(payer_code = '?') AS payer_missing,
  COUNT_IF(medical_specialty = '?') AS specialty_missing
FROM raw_diabetic_data;

-- ---------- 7. Optional: let your dbt role read RAW ----------
-- Replace DBT_ROLE with the role dbt will use.
-- GRANT USAGE ON DATABASE HEALTH_DB TO ROLE DBT_ROLE;
-- GRANT USAGE ON SCHEMA HEALTH_DB.RAW TO ROLE DBT_ROLE;
-- GRANT SELECT ON ALL TABLES IN SCHEMA HEALTH_DB.RAW TO ROLE DBT_ROLE;
-- GRANT USAGE ON WAREHOUSE HEALTH_WH TO ROLE DBT_ROLE;
