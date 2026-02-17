-- Pivots care-setting costs into columns per patient and assigns a spend bucket.
-- Grain: one row per person_id.

with pivoted as (
    select
          person_id
        , sum(case when care_setting = 'inpatient' then paid_amount else 0 end) as inpatient_paid
        , sum(case when care_setting = 'outpatient' then paid_amount else 0 end) as outpatient_paid
        , sum(case when care_setting = 'emergency' then paid_amount else 0 end) as emergency_paid
        , sum(case when care_setting = 'office' then paid_amount else 0 end) as office_paid
        , sum(case when care_setting = 'pharmacy' then paid_amount else 0 end) as pharmacy_paid
        , sum(case when care_setting = 'lab' then paid_amount else 0 end) as lab_paid
        , sum(case when care_setting = 'skilled_nursing' then paid_amount else 0 end) as skilled_nursing_paid
        , sum(case when care_setting = 'home_health' then paid_amount else 0 end) as home_health_paid
        , sum(case when care_setting not in (
            'inpatient', 'outpatient', 'emergency', 'office',
            'pharmacy', 'lab', 'skilled_nursing', 'home_health'
          ) then paid_amount else 0 end) as other_paid
        , sum(paid_amount) as total_paid
        , sum(allowed_amount) as total_allowed
        , sum(charge_amount) as total_charged
        , sum(claim_count) as total_claim_count
    from {{ ref('oncology__int_patient_cost_by_service') }}
    group by person_id
)

select
      *
    , total_paid - pharmacy_paid as medical_paid
    , case
        when total_paid = 0 then 'no_claims'
        when total_paid <= 5000 then 'low_0_5k'
        when total_paid <= 25000 then 'medium_5k_25k'
        when total_paid <= 100000 then 'high_25k_100k'
        else 'very_high_100k_plus'
      end as spend_bucket
from pivoted
