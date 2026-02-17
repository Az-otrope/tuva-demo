-- Identifies cancer patients by joining conditions to the cancer type mapping.
-- Grain: one row per person_id per cancer_type_group.

with cancer_conditions as (
    select
          c.person_id
        , c.icd_10_cm_code
        , c.normalized_description
        , c.recorded_date
        , c.condition_rank
        , c.claim_id
        , m.cancer_type_group
        , m.cancer_type_detail
    from {{ ref('oncology__stg_conditions') }} c
    inner join {{ ref('oncology__int_cancer_type_mapping') }} m
        on left(c.icd_10_cm_code, 3) = m.code_prefix
)

, cohort_by_cancer_type as (
    select
          person_id
        , cancer_type_group
        , cancer_type_detail
        , min(recorded_date) as first_diagnosis_date
        , max(recorded_date) as last_diagnosis_date
        , count(distinct claim_id) as diagnosis_claim_count
        , count(distinct icd_10_cm_code) as distinct_code_count
    from cancer_conditions
    group by
          person_id
        , cancer_type_group
        , cancer_type_detail
)

select
      c.person_id
    , c.cancer_type_group
    , c.cancer_type_detail
    , c.first_diagnosis_date
    , c.last_diagnosis_date
    , c.diagnosis_claim_count
    , c.distinct_code_count
    , p.gender
    , p.race
    , p.birth_date
    , p.death_date
    , p.death_flag
    , p.age
    , p.age_group
from cohort_by_cancer_type c
left join {{ ref('oncology__stg_patients') }} p
    on c.person_id = p.person_id
