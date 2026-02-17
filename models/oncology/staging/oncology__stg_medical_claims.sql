-- Staging: extract medical claims with costs and care setting identifiers
-- Maps place_of_service_code and bill_type_code to a simplified care_setting

select
      person_id
    , claim_id
    , claim_line_number
    , claim_start_date
    , claim_end_date
    , place_of_service_code
    , bill_type_code
    , case
        when place_of_service_code = '21' then 'inpatient'
        when place_of_service_code = '61' then 'inpatient'
        when place_of_service_code = '23' then 'emergency'
        when place_of_service_code in ('22', '19', '24') then 'outpatient'
        when place_of_service_code in ('11', '49', '50') then 'office'
        when place_of_service_code = '81' then 'lab'
        when place_of_service_code in ('31', '32', '33') then 'skilled_nursing'
        when place_of_service_code = '12' then 'home_health'
        when place_of_service_code = '20' then 'urgent_care'
        when place_of_service_code = '41' then 'ambulance'
        when place_of_service_code is null and left(bill_type_code, 2) = '11' then 'inpatient'
        when place_of_service_code is null and left(bill_type_code, 2) in ('13', '14') then 'outpatient'
        when place_of_service_code is null and left(bill_type_code, 2) = '85' then 'skilled_nursing'
        when place_of_service_code is null and left(bill_type_code, 2) = '32' then 'home_health'
        else 'other'
      end as care_setting
    , coalesce(paid_amount, 0) as paid_amount
    , coalesce(allowed_amount, 0) as allowed_amount
    , coalesce(charge_amount, 0) as charge_amount
    , data_source
from {{ ref('medical_claim') }}
