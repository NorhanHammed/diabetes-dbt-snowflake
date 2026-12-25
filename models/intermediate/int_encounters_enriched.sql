{%- set medication_columns = var('medication_columns') -%}
{%- set non_readmittable_ids = var('non_readmittable_discharge_ids') -%}

with encounters as (

    select * from {{ ref('stg_diabetic_encounters') }}

),

admission_type as (

    select * from {{ ref('admission_type') }}

),

discharge_disposition as (

    select * from {{ ref('discharge_disposition') }}

),

admission_source as (

    select * from {{ ref('admission_source') }}

),

joined as (

    select
        encounters.*,
        admission_type.description         as admission_type_desc,
        discharge_disposition.description  as discharge_disposition_desc,
        admission_source.description       as admission_source_desc

    from encounters
    left join admission_type
        on encounters.admission_type_id = admission_type.admission_type_id
    left join discharge_disposition
        on encounters.discharge_disposition_id = discharge_disposition.discharge_disposition_id
    left join admission_source
        on encounters.admission_source_id = admission_source.admission_source_id

),

final as (

    select
        *,

        -- Expired or hospice patients cannot be readmitted.
        coalesce(
            discharge_disposition_id not in ({{ non_readmittable_ids | join(', ') }}),
            true
        )                                                          as is_eligible_for_readmission,

        -- Visits in the year before this encounter.
        coalesce(number_outpatient, 0)
            + coalesce(number_emergency, 0)
            + coalesce(number_inpatient, 0)                        as total_prior_visits,

        -- Medications given during the encounter ('Steady', 'Up' or 'Down').
        (
            {%- for col in medication_columns %}
            iff({{ col }} in ('Steady', 'Up', 'Down'), 1, 0){{ ' +' if not loop.last }}
            {%- endfor %}
        )                                                          as num_meds_prescribed,

        -- Medications whose dosage was changed ('Up' or 'Down').
        (
            {%- for col in medication_columns %}
            iff({{ col }} in ('Up', 'Down'), 1, 0){{ ' +' if not loop.last }}
            {%- endfor %}
        )                                                          as num_meds_changed,

        -- The dataset has no dates: encounter_id order stands in for time.
        row_number() over (
            partition by patient_nbr order by encounter_id
        )                                                          as patient_encounter_seq,
        count(*) over (partition by patient_nbr)                   as patient_encounter_count

    from joined

)

select
    *,
    patient_encounter_seq = 1                                      as is_first_encounter
from final
