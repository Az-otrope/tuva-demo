[![Apache License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](https://opensource.org/licenses/Apache-2.0) ![dbt logo and version](https://img.shields.io/static/v1?logo=dbt&label=dbt-version&message=1.5.x&color=orange)

# The Tuva Project Demo — Oncology Population Analysis

## 🧰 What does this project do?

This project uses the [Tuva Health](https://thetuvaproject.com/) data framework to identify and profile cancer patients from synthetic claims data (1,000 patients). It builds dbt models that:

1. **Identify** all patients with cancer diagnoses using ICD-10-CM codes
2. **Segment** them by cancer type and cost tier
3. **Profile** their costs by care setting (inpatient, outpatient, ER, pharmacy, etc.)

---

## 📊 Key Findings

### Cancer Prevalence

- **412 out of 1,000 patients** (41.2%) have at least one cancer diagnosis
- Total oncology spend: **$8.84M** across all cancer patients
- Average per-patient spend: **$21,449**

### Top Cancer Types by Patient Count

| Cancer Type | Patients | Avg Spend | Total Spend |
|---|---|---|---|
| Non-melanoma skin cancer | 191 | $20,752 | $3.96M |
| Prostate cancer | 131 | $21,326 | $2.79M |
| Breast cancer | 73 | $22,812 | $1.67M |
| In-situ neoplasm (skin) | 63 | $24,916 | $1.57M |
| Bladder cancer | 29 | $21,972 | $637K |
| Kidney cancer | 28 | $27,060 | $758K |
| Lung cancer | 25 | $31,005 | $775K |
| Thyroid cancer | 24 | $16,652 | $400K |
| Non-Hodgkin lymphoma | 24 | $29,909 | $718K |
| Colorectal cancer | 20 | $19,391 | $388K |

### Cost Drivers by Care Setting

| Care Setting | Total Paid | Avg per Patient |
|---|---|---|
| Inpatient | $5.61M | $16,860 |
| Outpatient | $5.49M | $8,119 |
| Office visits | $4.80M | $6,218 |
| Pharmacy | $1.63M | $2,912 |
| Laboratory | $1.00M | $1,616 |
| Ambulance | $324K | $926 |
| Home health | $253K | $785 |
| Emergency room | $183K | $308 |

**Key insight**: Inpatient and outpatient settings account for ~57% of all cancer patient spending. Emergency care is a relatively small cost driver ($183K), suggesting this population primarily receives planned/scheduled care rather than acute emergency visits.

### Spend Distribution

| Spend Bucket | Patients | Avg Spend |
|---|---|---|
| Low ($0-$5K) | 45 | $3,356 |
| Medium ($5K-$25K) | 245 | $14,152 |
| High ($25K-$100K) | 117 | $41,589 |
| Very High ($100K+) | 5 | $131,568 |

The majority (59%) of cancer patients fall in the $5K-$25K range. A small cohort of 5 patients accounts for $658K in spend — these are potential care management candidates.

### Demographics

- **Female**: 240 patients (58%), avg spend $21,308, avg age 82.2
- **Male**: 172 patients (42%), avg spend $21,645, avg age 81.6
- Costs are similar across genders. The elderly skew reflects the synthetic dataset (Medicare population).

---

## 🔬 Methodology

### Defining "Cancer"

Cancer patients are identified using **ICD-10-CM diagnosis codes** from the Tuva `core.condition` table. A patient is included in the oncology cohort if they have at least one condition record with a normalized ICD-10-CM code in the following ranges:

- **C00-C96**: Malignant neoplasms (all primary cancer sites)
- **C7A-C7B**: Neuroendocrine tumors
- **D00-D09**: In-situ neoplasms (pre-invasive cancers)

The matching uses **3-character prefix logic** (`LEFT(code, 3)`), which is the standard approach for population-level oncology analytics. Each prefix maps to a `cancer_type_group` (e.g., `C34` → lung, `C50` → breast, `C61` → prostate).

### Data Ambiguities and Decisions

1. **Total costs vs. cancer-attributed costs**: We aggregate ALL claims for cancer patients, not just claims carrying a cancer diagnosis code. This captures related costs (surgery, chemotherapy, imaging, labs) that may not have a cancer code on every claim line. A more precise approach would use episode groupers, but that is out of scope.

2. **Care setting mapping**: The `core.medical_claim` table was not fully built in this environment, so we mapped care settings directly from `place_of_service_code` and `bill_type_code` on the raw `input_layer.medical_claim` table. Institutional claims (null POS) were classified using bill type (e.g., `11x` → inpatient, `13x` → outpatient).

3. **Primary cancer type**: For patients with multiple cancer types, the "primary" is determined by earliest diagnosis date. Patients can appear in multiple cancer type groups across the segmentation views.

4. **In-situ neoplasms (D00-D09)**: Included because they represent clinically significant pre-cancerous conditions that require monitoring and treatment, and are relevant for cost analysis.

### Architecture

```
models/oncology/
  staging/          (ephemeral - not materialized)
    oncology__stg_conditions.sql         ← core.condition filtered to ICD-10-CM
    oncology__stg_medical_claims.sql     ← input_layer.medical_claim + care setting mapping
    oncology__stg_pharmacy_claims.sql    ← input_layer.pharmacy_claim
    oncology__stg_patients.sql           ← input_layer.eligibility (demographics)
  intermediate/     (tables)
    oncology__int_cancer_type_mapping.sql ← ICD-10 prefix → cancer type group
    oncology__int_cancer_cohort.sql      ← cohort: one row per patient per cancer type
    oncology__int_patient_cost_by_service.sql  ← costs by care setting per patient
    oncology__int_patient_total_cost.sql       ← pivoted costs + spend bucket
  marts/            (tables)
    oncology__patient_summary.sql        ← one row per patient (wide fact table)
    oncology__cancer_type_summary.sql    ← aggregate by cancer type
    oncology__cost_by_care_setting.sql   ← cancer type × care setting
    oncology__spend_bucket_summary.sql   ← distribution by spend tier
```

### DAG

```
core.condition ─> stg_conditions ──┐
                                    ├─> int_cancer_cohort ──┐
int_cancer_type_mapping ───────────┘                        │
                                                            │
eligibility ─> stg_patients ──> (joined in cohort)          │
                                                            │
medical_claim ─> stg_medical_claims ──┐                     │
                                       ├─> int_patient_cost_by_service
pharmacy_claim ─> stg_pharmacy_claims ┘         │
                                                v
                                     int_patient_total_cost
                                                │
          ┌─────────────────────────────────────┤
          v                   v                 v
 patient_summary   cost_by_care_setting   spend_bucket_summary
          │
          v
 cancer_type_summary
```

### Running the Models

```bash
dbt run --select tag:oncology     # build oncology models only
dbt test --select tag:oncology    # run data tests
```

---

## 🤖 AI Usage Log

AI (Claude) was used throughout this project. Here is a summary of how it was used and where corrections were needed:

### How AI accelerated the build

- **ICD-10 code research**: AI generated the full mapping of ICD-10-CM 3-character prefixes (C00-C96, C7A/C7B, D00-D09) to cancer type groups. This was validated against [icd10data.com](https://www.icd10data.com/) — the groupings are accurate.
- **Place of service mapping**: AI generated the mapping from CMS place-of-service codes to simplified care setting categories. Cross-referenced with the `terminology.place_of_service` table in the Tuva package.
- **SQL model generation**: All 12 SQL model files were generated by AI based on an approved implementation plan.
- **Project structure**: AI recommended the staging → intermediate → marts architecture and the naming conventions aligned with Tuva package patterns.
- **Data exploration**: AI queried the DuckDB database to understand what tables/columns existed, identify that some core models weren't fully built, and adapt the approach accordingly.

### Where AI needed correction

- **Missing core tables**: AI initially planned to reference `core.medical_claim` and `core.patient`, which didn't exist in the database. Had to adapt to use `input_layer` tables directly and build care setting logic from `place_of_service_code`.
- **DuckDB syntax**: AI was reminded to use DuckDB-compatible functions (`string_agg`, `date_diff`) instead of generic SQL (`listagg`, `datediff`).
- **dbt ref syntax**: AI needed to use two-argument `ref('the_tuva_project', 'core__condition')` for cross-package references due to the project's `require_ref_searches_node_package_before_root` flag.

---

## ✅ How to get started

### Pre-requisites
You only need one thing installed:
1. [uv](https://docs.astral.sh/uv/getting-started/) - a fast Python package manager. Installation is simple and OS-agnostic:
   ```bash
   curl -LsSf https://astral.sh/uv/install.sh | sh
   ```

**Note:** This demo uses DuckDB as the database, so you don't need to configure a connection to an external data warehouse.

### Getting Started
Complete the following steps to run the demo:

1. Clone this repo to your local machine.
2. Install Python dependencies:
   ```bash
   uv sync
   ```
3. Activate the virtual environment:
   ```bash
   source .venv/bin/activate
   ```
4. Install dbt packages:
   ```bash
   dbt deps
   ```
5. Build the full project (~20 minutes for initial build):
   ```bash
   dbt build
   ```
6. Build the oncology models specifically:
   ```bash
   dbt run --select tag:oncology
   dbt test --select tag:oncology
   ```
7. Launch the Oncology Population Dashboard:
   ```bash
   streamlit run app.py
   ```

### Dashboard Preview

| | |
|---|---|
| ![Dashboard](image.png) | ![Dashboard](image%20copy.png) |
| ![Dashboard](image%20copy%202.png) | ![Dashboard](image%20copy%203.png) |

The `profiles.yml` file is pre-configured for DuckDB — no additional setup needed.
