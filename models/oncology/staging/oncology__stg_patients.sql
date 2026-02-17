-- Staging: extract patient demographics from eligibility
-- Uses most recent eligibility record per patient for demographics

with ranked as (
    select
          person_id
        , gender
        , race
        , birth_date
        , death_date
        , death_flag
        , row_number() over (
            partition by person_id
            order by enrollment_end_date desc
          ) as rn
    from {{ ref('eligibility') }}
    where person_id is not null
)

select
      person_id
    , gender
    , race
    , birth_date
    , death_date
    , death_flag
    , date_diff('year', birth_date, current_date) as age
    , case
        when date_diff('year', birth_date, current_date) < 18 then '0-17'
        when date_diff('year', birth_date, current_date) < 30 then '18-29'
        when date_diff('year', birth_date, current_date) < 40 then '30-39'
        when date_diff('year', birth_date, current_date) < 50 then '40-49'
        when date_diff('year', birth_date, current_date) < 65 then '50-64'
        when date_diff('year', birth_date, current_date) < 75 then '65-74'
        when date_diff('year', birth_date, current_date) < 85 then '75-84'
        else '85+'
      end as age_group
from ranked
where rn = 1
