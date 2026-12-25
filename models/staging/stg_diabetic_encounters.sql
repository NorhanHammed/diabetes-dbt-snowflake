{%- set medication_columns = [
    'metformin', 'repaglinide', 'nateglinide', 'chlorpropamide', 'glimepiride',
    'acetohexamide', 'glipizide', 'glyburide', 'tolbutamide', 'pioglitazone',
    'rosiglitazone', 'acarbose', 'miglitol', 'troglitazone', 'tolazamide',
    'examide', 'citoglipton', 'insulin',
    'glyburide_metformin', 'glipizide_metformin', 'glimepiride_pioglitazone',
    'metformin_rosiglitazone', 'metformin_pioglitazone'
] -%}

{%- set integer_columns = [
    'admission_type_id', 'discharge_disposition_id', 'admission_source_id',
    'time_in_hospital', 'num_lab_procedures', 'num_procedures', 'num_medications',
    'number_outpatient', 'number_emergency', 'number_inpatient', 'number_diagnoses'
] -%}

with source as (

    select * from {{ source('raw', 'raw_diabetic_data') }}

),

-- Step 1: turn '?' into NULL and cast to proper types.
cleaned as (

    select
        -- identifiers
        try_cast({{ null_if_missing('encounter_id') }} as bigint)  as encounter_id,
        try_cast({{ null_if_missing('patient_nbr') }} as bigint)   as patient_nbr,

        -- demographics
        {{ null_if_missing('race') }}                              as race,
        {{ null_if_missing('gender') }}                            as gender,
        {{ null_if_missing('age') }}                               as age_band,
        {{ null_if_missing('weight') }}                            as weight_band,

        -- encounter details (ids and counts)
        {%- for col in integer_columns %}
        try_cast({{ null_if_missing(col) }} as integer)            as {{ col }},
        {%- endfor %}

        {{ null_if_missing('payer_code') }}                        as payer_code,
        {{ null_if_missing('medical_specialty') }}                 as medical_specialty,

        -- ICD-9 codes stay text: some start with V or E (for example 'V57')
        {{ null_if_missing('diag_1') }}                            as diag_1,
        {{ null_if_missing('diag_2') }}                            as diag_2,
        {{ null_if_missing('diag_3') }}                            as diag_3,

        -- lab results ('None' = test not done, kept as a value)
        {{ null_if_missing('max_glu_serum') }}                     as max_glu_serum,
        {{ null_if_missing('a1cresult') }}                         as a1c_result,

        -- medications: 'No' / 'Steady' / 'Up' / 'Down'
        {%- for col in medication_columns %}
        {{ null_if_missing(col) }}                                 as {{ col }},
        {%- endfor %}

        {{ null_if_missing('change') }}                            as med_change,
        {{ null_if_missing('diabetesmed') }}                       as diabetes_med,
        {{ null_if_missing('readmitted') }}                        as readmitted,

        loaded_at

    from source

),

-- Step 2: derive numeric columns from the bands and add boolean flags.
final as (

    select
        *,

        -- '[70-80)' -> age_min = 70, age_max = 80 (upper bound is exclusive)
        try_cast(split_part(translate(age_band, '[)', ''), '-', 1) as integer) as age_min,
        try_cast(split_part(translate(age_band, '[)', ''), '-', 2) as integer) as age_max,

        -- '[75-100)' -> 75 / 100 ; '>200' -> 200 / NULL (open-ended)
        case
            when weight_band like '>%'
                then try_cast(ltrim(weight_band, '>') as integer)
            else try_cast(split_part(translate(weight_band, '[)', ''), '-', 1) as integer)
        end                                                        as weight_min,
        case
            when weight_band like '>%' then null
            else try_cast(split_part(translate(weight_band, '[)', ''), '-', 2) as integer)
        end                                                        as weight_max,

        readmitted = '<30'                                         as is_readmitted_30d,
        readmitted <> 'NO'                                         as is_readmitted_any,
        med_change = 'Ch'                                          as has_med_change,
        diabetes_med = 'Yes'                                       as is_on_diabetes_med

    from cleaned

)

select
    *,
    (age_min + age_max) / 2.0                                      as age_mid
from final
