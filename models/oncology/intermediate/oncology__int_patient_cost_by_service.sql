-- Aggregates all medical and pharmacy claim costs for cancer patients
-- broken out by care_setting. Grain: one row per person per care_setting.

with cancer_patients as (
    select distinct person_id
    from {{ ref('oncology__int_cancer_cohort') }}
)

, medical_costs as (
    select
          mc.person_id
        , mc.care_setting
        , sum(mc.paid_amount) as paid_amount
        , sum(mc.allowed_amount) as allowed_amount
        , sum(mc.charge_amount) as charge_amount
        , count(distinct mc.claim_id) as claim_count
    from {{ ref('oncology__stg_medical_claims') }} mc
    inner join cancer_patients cp
        on mc.person_id = cp.person_id
    group by
          mc.person_id
        , mc.care_setting
)

, pharmacy_costs as (
    select
          pc.person_id
        , 'pharmacy' as care_setting
        , sum(pc.paid_amount) as paid_amount
        , sum(pc.allowed_amount) as allowed_amount
        , sum(pc.charge_amount) as charge_amount
        , count(distinct pc.claim_id) as claim_count
    from {{ ref('oncology__stg_pharmacy_claims') }} pc
    inner join cancer_patients cp
        on pc.person_id = cp.person_id
    group by pc.person_id
)

select * from medical_costs
union all
select * from pharmacy_costs
