-- Patient-level summary: one row per cancer patient with demographics,
-- cancer types, cost breakdown by care setting, and spend bucket.

with primary_cancer as (
    select
          person_id
        , cancer_type_group as primary_cancer_type
        , cancer_type_detail as primary_cancer_detail
        , first_diagnosis_date
    from (
        select
              *
            , row_number() over (
                partition by person_id
                order by first_diagnosis_date asc, diagnosis_claim_count desc
              ) as rn
        from {{ ref('oncology__int_cancer_cohort') }}
    ) ranked
    where rn = 1
)

, all_cancer_types as (
    select
          person_id
        , string_agg(distinct cancer_type_group, ', ' order by cancer_type_group) as cancer_types
        , count(distinct cancer_type_group) as cancer_type_count
        , min(first_diagnosis_date) as earliest_diagnosis_date
        , max(last_diagnosis_date) as latest_diagnosis_date
    from {{ ref('oncology__int_cancer_cohort') }}
    group by person_id
)

, demographics as (
    select distinct
          person_id
        , gender
        , race
        , birth_date
        , death_date
        , death_flag
        , age
        , age_group
    from {{ ref('oncology__int_cancer_cohort') }}
)

select
      d.person_id
    , d.gender
    , d.race
    , d.birth_date
    , d.death_date
    , d.death_flag
    , d.age
    , d.age_group
    , pc.primary_cancer_type
    , pc.primary_cancer_detail
    , act.cancer_types
    , act.cancer_type_count
    , act.earliest_diagnosis_date
    , act.latest_diagnosis_date
    , coalesce(tc.inpatient_paid, 0) as inpatient_paid
    , coalesce(tc.outpatient_paid, 0) as outpatient_paid
    , coalesce(tc.emergency_paid, 0) as emergency_paid
    , coalesce(tc.office_paid, 0) as office_paid
    , coalesce(tc.pharmacy_paid, 0) as pharmacy_paid
    , coalesce(tc.lab_paid, 0) as lab_paid
    , coalesce(tc.skilled_nursing_paid, 0) as skilled_nursing_paid
    , coalesce(tc.home_health_paid, 0) as home_health_paid
    , coalesce(tc.other_paid, 0) as other_paid
    , coalesce(tc.total_paid, 0) as total_paid
    , coalesce(tc.medical_paid, 0) as medical_paid
    , coalesce(tc.total_allowed, 0) as total_allowed
    , coalesce(tc.total_charged, 0) as total_charged
    , coalesce(tc.total_claim_count, 0) as total_claim_count
    , coalesce(tc.spend_bucket, 'no_claims') as spend_bucket
from demographics d
inner join primary_cancer pc
    on d.person_id = pc.person_id
inner join all_cancer_types act
    on d.person_id = act.person_id
left join {{ ref('oncology__int_patient_total_cost') }} tc
    on d.person_id = tc.person_id
