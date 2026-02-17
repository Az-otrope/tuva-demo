-- Staging: extract pharmacy claims with cost fields

select
      person_id
    , claim_id
    , claim_line_number
    , dispensing_date
    , ndc_code
    , days_supply
    , coalesce(paid_amount, 0) as paid_amount
    , coalesce(allowed_amount, 0) as allowed_amount
    , coalesce(charge_amount, 0) as charge_amount
    , data_source
from {{ ref('pharmacy_claim') }}
