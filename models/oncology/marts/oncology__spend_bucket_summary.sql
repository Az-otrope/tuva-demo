-- Population distribution by spend bucket crossed with primary cancer type.

select
      spend_bucket
    , primary_cancer_type
    , count(*) as patient_count
    , round(sum(total_paid), 2) as total_paid
    , round(avg(total_paid), 2) as avg_total_paid
    , round(min(total_paid), 2) as min_total_paid
    , round(max(total_paid), 2) as max_total_paid
    , round(avg(inpatient_paid), 2) as avg_inpatient_paid
    , round(avg(outpatient_paid), 2) as avg_outpatient_paid
    , round(avg(emergency_paid), 2) as avg_emergency_paid
    , round(avg(office_paid), 2) as avg_office_paid
    , round(avg(pharmacy_paid), 2) as avg_pharmacy_paid
    , round(avg(age), 1) as avg_age
    , sum(case when death_flag = 1 then 1 else 0 end) as deceased_count
from {{ ref('oncology__patient_summary') }}
group by
      spend_bucket
    , primary_cancer_type
