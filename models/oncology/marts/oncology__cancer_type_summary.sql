-- Aggregate summary by cancer type: patient count, cost breakdown,
-- and demographic distribution.

select
      c.cancer_type_group
    , c.cancer_type_detail
    , count(distinct c.person_id) as patient_count
    , round(avg(ps.total_paid), 2) as avg_total_paid
    , round(sum(ps.total_paid), 2) as sum_total_paid
    , round(avg(ps.inpatient_paid), 2) as avg_inpatient_paid
    , round(avg(ps.outpatient_paid), 2) as avg_outpatient_paid
    , round(avg(ps.emergency_paid), 2) as avg_emergency_paid
    , round(avg(ps.office_paid), 2) as avg_office_paid
    , round(avg(ps.pharmacy_paid), 2) as avg_pharmacy_paid
    , sum(case when c.gender = 'female' then 1 else 0 end) as female_count
    , sum(case when c.gender = 'male' then 1 else 0 end) as male_count
    , round(avg(c.age), 1) as avg_age
from {{ ref('oncology__int_cancer_cohort') }} c
left join {{ ref('oncology__patient_summary') }} ps
    on c.person_id = ps.person_id
group by
      c.cancer_type_group
    , c.cancer_type_detail
