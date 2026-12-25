with enriched as (

    select * from {{ ref('int_encounters_enriched') }}

)

select
    -- keys
    encounter_id,
    patient_nbr,
    patient_encounter_seq,
    patient_encounter_count,
    is_first_encounter,

    -- patient demographics
    race,
    gender,
    age_band,
    age_min,
    age_max,
    age_mid,
    weight_band,
    weight_min,
    weight_max,
    payer_code,

    -- admission and discharge
    admission_type_id,
    admission_type_desc,
    admission_source_id,
    admission_source_desc,
    discharge_disposition_id,
    discharge_disposition_desc,
    medical_specialty,

    -- utilisation
    time_in_hospital,
    num_lab_procedures,
    num_procedures,
    num_medications,
    number_outpatient,
    number_emergency,
    number_inpatient,
    total_prior_visits,
    number_diagnoses,

    -- diagnoses (raw ICD-9 codes)
    diag_1,
    diag_2,
    diag_3,

    -- lab results ('None' = test not done)
    max_glu_serum,
    a1c_result,

    -- medications
    num_meds_prescribed,
    num_meds_changed,
    has_med_change,
    is_on_diabetes_med,

    -- readmission outcome
    readmitted,
    is_readmitted_30d,
    is_readmitted_any,
    is_eligible_for_readmission,

    loaded_at

from enriched
