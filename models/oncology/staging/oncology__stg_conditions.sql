-- Staging: extract cancer-related ICD-10-CM conditions from core.condition
-- Strips dots from normalized codes for consistent 3-character prefix matching

select
      person_id
    , condition_id
    , claim_id
    , encounter_id
    , recorded_date
    , condition_rank
    , normalized_code_type
    , replace(normalized_code, '.', '') as icd_10_cm_code
    , normalized_description
    , source_code
    , source_code_type
    , data_source
from {{ ref('the_tuva_project', 'core__condition') }}
where normalized_code_type = 'icd-10-cm'
  and normalized_code is not null
