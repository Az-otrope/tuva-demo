-- Cost breakdown at the intersection of cancer type and care setting.
-- Grain: one row per cancer_type_group per care_setting.

select
      coh.cancer_type_group
    , coh.cancer_type_detail
    , cs.care_setting
    , count(distinct coh.person_id) as patient_count
    , round(sum(cs.paid_amount), 2) as total_paid
    , round(avg(cs.paid_amount), 2) as avg_paid_per_patient
    , round(sum(cs.allowed_amount), 2) as total_allowed
    , round(sum(cs.charge_amount), 2) as total_charged
    , sum(cs.claim_count) as total_claims
from {{ ref('oncology__int_cancer_cohort') }} coh
inner join {{ ref('oncology__int_patient_cost_by_service') }} cs
    on coh.person_id = cs.person_id
group by
      coh.cancer_type_group
    , coh.cancer_type_detail
    , cs.care_setting
