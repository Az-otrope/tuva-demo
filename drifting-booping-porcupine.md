# Oncology Population dbt Models + Technical Document

## Context

This project uses the Tuva Health framework (v0.17.0) on DuckDB with 1,000 synthetic patients. The goal is to build a set of dbt models that identify cancer patients, segment them by cancer type and spend, and profile their costs by care setting. A companion technical document will describe the methodology.

Tuva already provides `core__condition` (normalized ICD-10-CM codes), `core__medical_claim` (costs + service categories), `core__pharmacy_claim`, `core__patient`, and `chronic_conditions` models that identify a few specific cancer types. Our oncology models will extend this with **comprehensive** cancer cohort identification across all ICD-10 malignant neoplasm codes (C00-C97, C7A, C7B, D00-D09).

---

## Files to Create

```
models/oncology/
  staging/
    oncology__stg_conditions.sql         # ICD-10-CM conditions from core__condition
    oncology__stg_medical_claims.sql     # Claims + costs from core__medical_claim
    oncology__stg_pharmacy_claims.sql    # Rx claims from core__pharmacy_claim
    oncology__stg_patients.sql           # Demographics from core__patient
  intermediate/
    oncology__int_cancer_type_mapping.sql # ICD-10 prefix -> cancer type group
    oncology__int_cancer_cohort.sql      # Cancer patients identified
    oncology__int_patient_cost_by_service.sql  # Costs by service category
    oncology__int_patient_total_cost.sql       # Pivoted costs + spend bucket
  marts/
    oncology__patient_summary.sql        # One row per patient (wide)
    oncology__cancer_type_summary.sql    # Aggregate by cancer type
    oncology__cost_by_service_category.sql    # Cancer type x service category
    oncology__spend_bucket_summary.sql   # Distribution by spend tier
  _oncology_models.yml                   # Schema documentation

docs/
  oncology_technical_document.md         # Technical document
```

## Files to Modify

- [dbt_project.yml](dbt_project.yml) - Add oncology model config block

---

## Model Design

### DAG

```
core__condition ─> stg_conditions ──┐
                                     ├─> int_cancer_cohort ──┐
int_cancer_type_mapping ────────────┘                        │
                                                             │
core__patient ─> stg_patients ──> (used in cohort above)     │
                                                             │
core__medical_claim ─> stg_medical_claims ──┐                │
                                             ├─> int_patient_cost_by_service
core__pharmacy_claim ─> stg_pharmacy_claims ┘        │
                                                     v
                                          int_patient_total_cost
                                                     │
           ┌─────────────────────────────────────────┤
           v                    v                    v
  patient_summary    cost_by_service_category   spend_bucket_summary
           │
           v
  cancer_type_summary
```

### Staging (ephemeral)

1. **oncology__stg_conditions** - Select from `core__condition` where `normalized_code_type = 'icd-10-cm'`, strip dots from `normalized_code` via `replace(normalized_code, '.', '')`
2. **oncology__stg_medical_claims** - Select cost/service category fields from `core__medical_claim`
3. **oncology__stg_pharmacy_claims** - Select cost fields from `core__pharmacy_claim`
4. **oncology__stg_patients** - Select demographics from `core__patient`

### Intermediate (table)

5. **oncology__int_cancer_type_mapping** - Pure SQL values mapping each 3-char ICD-10-CM prefix to a `cancer_type_group` (e.g., `C34` -> `lung`, `C50` -> `breast`, `C61` -> `prostate`, `C15-C26` -> `digestive`, `C81-C96` -> `lymphoid_hematopoietic`, etc.)
6. **oncology__int_cancer_cohort** - Join `stg_conditions` to `cancer_type_mapping` on `left(normalized_code, 3) = code_prefix`. Group by `person_id + cancer_type_group` with first/last diagnosis dates. Enrich with demographics from `stg_patients`. Grain: one row per person per cancer type.
7. **oncology__int_patient_cost_by_service** - Get distinct cancer `person_id`s from cohort. Inner join to `stg_medical_claims` and `stg_pharmacy_claims` (pharmacy gets `service_category_1 = 'pharmacy'`). Aggregate `paid_amount`/`allowed_amount`/`charge_amount` by person + service_category_1. Grain: one row per person per service category.
8. **oncology__int_patient_total_cost** - Pivot service categories into columns. Compute `total_paid`, `medical_paid`. Assign `spend_bucket` using thresholds: $0 / $5K / $25K / $100K.

### Marts (table)

9. **oncology__patient_summary** - One row per patient. Primary cancer type (earliest diagnosed), comma-separated list of all cancer types, demographics, pivoted cost columns, spend bucket.
10. **oncology__cancer_type_summary** - One row per cancer type. Patient count, avg/sum costs by service category, demographic breakdown.
11. **oncology__cost_by_service_category** - One row per cancer type x service category. Total/avg paid, claim counts.
12. **oncology__spend_bucket_summary** - One row per spend bucket x primary cancer type. Patient count, cost stats, avg age.

---

## Key Design Decisions

- **3-char prefix matching** (`left(code, 3)`) instead of exhaustive code lists - simpler, standard for population analytics
- **Total patient costs** (all claims for cancer patients), not just cancer-attributed claims - captures related treatment costs (surgery, chemo, imaging)
- **DuckDB-compatible SQL** - use `string_agg()` not `listagg()`, `row_number()` for "primary" selection
- **Two-argument ref** for Tuva models: `ref('the_tuva_project', 'core__condition')` since `require_ref_searches_node_package_before_root: true`
- **Spend bucket thresholds** ($0/$5K/$25K/$100K) as reasonable defaults for synthetic data

---

## dbt_project.yml Addition

```yaml
models:
  the_tuva_project_demo:
    oncology:
      +schema: oncology
      +tags: [oncology]
      staging:
        +materialized: ephemeral
      intermediate:
        +materialized: table
      marts:
        +materialized: table
```

---

## Technical Document Outline

The `docs/oncology_technical_document.md` will cover:
1. Executive Summary
2. Data Sources & Dependencies (Tuva core models, relationship to existing chronic conditions)
3. Methodology (cohort identification via ICD-10, cancer type classification, cost aggregation, spend buckets)
4. Model Architecture (DAG, staging/intermediate/marts descriptions)
5. Data Dictionary (key fields, cancer type groups, spend buckets)
6. Usage Guide (running models, example queries)
7. Assumptions & Limitations

---

## Verification

1. `dbt run --select tag:oncology` - all 12 models build successfully
2. `dbt test --select tag:oncology` - all schema tests pass
3. Query `oncology__patient_summary` to verify cancer patients are identified with costs
4. Query `oncology__cancer_type_summary` to verify cancer type segmentation
5. Query `oncology__cost_by_service_category` to verify care setting breakdown
