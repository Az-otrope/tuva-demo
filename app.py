import streamlit as st
import duckdb
import plotly.express as px
import plotly.graph_objects as go

st.set_page_config(
    page_title="Oncology Population Dashboard",
    page_icon="🏥",
    layout="wide",
)

DB_PATH = "local.duckdb"


@st.cache_resource
def get_connection():
    return duckdb.connect(DB_PATH, read_only=True)


def query(sql: str):
    con = get_connection()
    return con.execute(sql).fetchdf()


# ── Sidebar filters ──
st.sidebar.title("Filters")

all_cancer_types = query(
    "SELECT DISTINCT cancer_type_group FROM oncology.oncology__cancer_type_summary ORDER BY 1"
)["cancer_type_group"].tolist()

selected_cancer_types = st.sidebar.multiselect(
    "Cancer Type",
    options=all_cancer_types,
    default=all_cancer_types,
)

all_genders = query(
    "SELECT DISTINCT gender FROM oncology.oncology__patient_summary WHERE gender IS NOT NULL ORDER BY 1"
)["gender"].tolist()

selected_genders = st.sidebar.multiselect(
    "Gender",
    options=all_genders,
    default=all_genders,
)

age_groups = query(
    "SELECT DISTINCT age_group FROM oncology.oncology__patient_summary ORDER BY 1"
)["age_group"].tolist()

selected_age_groups = st.sidebar.multiselect(
    "Age Group",
    options=age_groups,
    default=age_groups,
)

# Build filter clause for patient_summary queries
cancer_type_filter = ", ".join(f"'{ct}'" for ct in selected_cancer_types)
gender_filter = ", ".join(f"'{g}'" for g in selected_genders)
age_group_filter = ", ".join(f"'{ag}'" for ag in selected_age_groups)

where_clause = f"""
WHERE primary_cancer_type IN ({cancer_type_filter})
  AND gender IN ({gender_filter})
  AND age_group IN ({age_group_filter})
"""

# ── Title ──
st.title("🏥 Oncology Population Dashboard")
st.markdown("Characterizing cancer patients from synthetic claims data (Tuva Project)")

# ── KPI row ──
total_pop = query("SELECT count(distinct person_id) as n FROM input_layer.eligibility")["n"][0]
kpi = query(f"""
    SELECT
        count(*) as patients,
        round(sum(total_paid), 0) as total_spend,
        round(avg(total_paid), 0) as avg_spend,
        round(avg(age), 1) as avg_age
    FROM oncology.oncology__patient_summary
    {where_clause}
""")

col1, col2, col3, col4, col5 = st.columns(5)
col1.metric("Total Population", f"{total_pop:,}")
col2.metric("Cancer Patients", f"{int(kpi['patients'][0]):,}")
col3.metric("Total Spend", f"${kpi['total_spend'][0]:,.0f}")
col4.metric("Avg Spend / Patient", f"${kpi['avg_spend'][0]:,.0f}")
col5.metric("Avg Age", f"{kpi['avg_age'][0]}")

st.divider()

# ── Row 1: Cancer type distribution + Cost by care setting ──
left, right = st.columns(2)

with left:
    st.subheader("Patients by Cancer Type")
    df_cancer = query(f"""
        SELECT
            c.cancer_type_group,
            count(distinct c.person_id) as patient_count
        FROM oncology.oncology__int_cancer_cohort c
        INNER JOIN oncology.oncology__patient_summary ps ON c.person_id = ps.person_id
        {where_clause.replace('primary_cancer_type', 'ps.primary_cancer_type').replace('gender', 'ps.gender').replace('age_group', 'ps.age_group')}
        GROUP BY c.cancer_type_group
        ORDER BY patient_count DESC
    """)
    if not df_cancer.empty:
        fig = px.bar(
            df_cancer,
            x="patient_count",
            y="cancer_type_group",
            orientation="h",
            color="patient_count",
            color_continuous_scale="Reds",
        )
        fig.update_layout(
            yaxis=dict(categoryorder="total ascending"),
            showlegend=False,
            coloraxis_showscale=False,
            height=500,
            margin=dict(l=0, r=0, t=10, b=0),
        )
        fig.update_xaxes(title="Patient Count")
        fig.update_yaxes(title="")
        st.plotly_chart(fig, use_container_width=True)

with right:
    st.subheader("Total Spend by Care Setting")
    df_care = query(f"""
        SELECT
            cs.care_setting,
            round(sum(cs.paid_amount), 0) as total_paid
        FROM oncology.oncology__int_patient_cost_by_service cs
        INNER JOIN oncology.oncology__patient_summary ps ON cs.person_id = ps.person_id
        {where_clause.replace('primary_cancer_type', 'ps.primary_cancer_type').replace('gender', 'ps.gender').replace('age_group', 'ps.age_group')}
        GROUP BY cs.care_setting
        ORDER BY total_paid DESC
    """)
    if not df_care.empty:
        fig = px.pie(
            df_care,
            values="total_paid",
            names="care_setting",
            color_discrete_sequence=px.colors.qualitative.Set2,
        )
        fig.update_traces(textinfo="label+percent", textposition="outside")
        fig.update_layout(
            showlegend=False,
            height=500,
            margin=dict(l=0, r=0, t=10, b=0),
        )
        st.plotly_chart(fig, use_container_width=True)

st.divider()

# ── Row 2: Spend bucket + Avg cost by cancer type ──
left2, right2 = st.columns(2)

with left2:
    st.subheader("Patient Distribution by Spend Bucket")
    df_bucket = query(f"""
        SELECT
            spend_bucket,
            count(*) as patients,
            round(avg(total_paid), 0) as avg_paid
        FROM oncology.oncology__patient_summary
        {where_clause}
        GROUP BY spend_bucket
        ORDER BY CASE spend_bucket
            WHEN 'no_claims' THEN 0
            WHEN 'low_0_5k' THEN 1
            WHEN 'medium_5k_25k' THEN 2
            WHEN 'high_25k_100k' THEN 3
            WHEN 'very_high_100k_plus' THEN 4
        END
    """)
    if not df_bucket.empty:
        bucket_labels = {
            "no_claims": "No Claims",
            "low_0_5k": "$0 - $5K",
            "medium_5k_25k": "$5K - $25K",
            "high_25k_100k": "$25K - $100K",
            "very_high_100k_plus": "$100K+",
        }
        df_bucket["label"] = df_bucket["spend_bucket"].map(bucket_labels)
        fig = px.bar(
            df_bucket,
            x="label",
            y="patients",
            text="patients",
            color="avg_paid",
            color_continuous_scale="YlOrRd",
        )
        fig.update_layout(
            coloraxis_colorbar_title="Avg Spend",
            height=400,
            margin=dict(l=0, r=0, t=10, b=0),
        )
        fig.update_xaxes(title="Spend Bucket")
        fig.update_yaxes(title="Patients")
        fig.update_traces(textposition="outside")
        st.plotly_chart(fig, use_container_width=True)

with right2:
    st.subheader("Avg Total Spend by Cancer Type")
    df_avg_cost = query(f"""
        SELECT
            c.cancer_type_group,
            round(avg(ps.total_paid), 0) as avg_total_paid,
            count(distinct c.person_id) as patient_count
        FROM oncology.oncology__int_cancer_cohort c
        INNER JOIN oncology.oncology__patient_summary ps ON c.person_id = ps.person_id
        {where_clause.replace('primary_cancer_type', 'ps.primary_cancer_type').replace('gender', 'ps.gender').replace('age_group', 'ps.age_group')}
        GROUP BY c.cancer_type_group
        HAVING count(distinct c.person_id) >= 3
        ORDER BY avg_total_paid DESC
    """)
    if not df_avg_cost.empty:
        fig = px.bar(
            df_avg_cost,
            x="avg_total_paid",
            y="cancer_type_group",
            orientation="h",
            color="avg_total_paid",
            color_continuous_scale="Blues",
            hover_data=["patient_count"],
        )
        fig.update_layout(
            yaxis=dict(categoryorder="total ascending"),
            coloraxis_showscale=False,
            height=400,
            margin=dict(l=0, r=0, t=10, b=0),
        )
        fig.update_xaxes(title="Avg Total Paid ($)")
        fig.update_yaxes(title="")
        st.plotly_chart(fig, use_container_width=True)

st.divider()

# ── Row 3: Cost heatmap (cancer type x care setting) ──
st.subheader("Cost Heatmap: Cancer Type × Care Setting")
df_heatmap = query(f"""
    SELECT
        coh.cancer_type_group,
        cs.care_setting,
        round(avg(cs.paid_amount), 0) as avg_paid
    FROM oncology.oncology__int_cancer_cohort coh
    INNER JOIN oncology.oncology__int_patient_cost_by_service cs
        ON coh.person_id = cs.person_id
    INNER JOIN oncology.oncology__patient_summary ps ON coh.person_id = ps.person_id
    {where_clause.replace('primary_cancer_type', 'ps.primary_cancer_type').replace('gender', 'ps.gender').replace('age_group', 'ps.age_group')}
    GROUP BY coh.cancer_type_group, cs.care_setting
""")
if not df_heatmap.empty:
    pivot = df_heatmap.pivot(
        index="cancer_type_group", columns="care_setting", values="avg_paid"
    ).fillna(0)
    fig = px.imshow(
        pivot,
        text_auto=".0f",
        color_continuous_scale="YlOrRd",
        aspect="auto",
    )
    fig.update_layout(
        height=500,
        margin=dict(l=0, r=0, t=10, b=0),
        coloraxis_colorbar_title="Avg Paid ($)",
    )
    fig.update_xaxes(title="Care Setting")
    fig.update_yaxes(title="Cancer Type")
    st.plotly_chart(fig, use_container_width=True)

st.divider()

# ── Row 4: Demographics ──
st.subheader("Demographics")
dem_left, dem_right = st.columns(2)

with dem_left:
    df_gender = query(f"""
        SELECT gender, count(*) as cnt
        FROM oncology.oncology__patient_summary
        {where_clause}
        GROUP BY gender
    """)
    if not df_gender.empty:
        fig = px.pie(df_gender, values="cnt", names="gender", title="By Gender")
        fig.update_layout(height=350, margin=dict(l=0, r=0, t=40, b=0))
        st.plotly_chart(fig, use_container_width=True)

with dem_right:
    df_age = query(f"""
        SELECT age_group, count(*) as cnt
        FROM oncology.oncology__patient_summary
        {where_clause}
        GROUP BY age_group
        ORDER BY CASE age_group
            WHEN '0-17' THEN 0 WHEN '18-29' THEN 1 WHEN '30-39' THEN 2
            WHEN '40-49' THEN 3 WHEN '50-64' THEN 4 WHEN '65-74' THEN 5
            WHEN '75-84' THEN 6 WHEN '85+' THEN 7
        END
    """)
    if not df_age.empty:
        fig = px.bar(df_age, x="age_group", y="cnt", title="By Age Group", text="cnt")
        fig.update_traces(textposition="outside")
        fig.update_layout(height=350, margin=dict(l=0, r=0, t=40, b=0))
        fig.update_xaxes(title="Age Group")
        fig.update_yaxes(title="Patients")
        st.plotly_chart(fig, use_container_width=True)

st.divider()

# ── Row 5: Patient-level data table ──
st.subheader("Patient-Level Data")

df_patients = query(f"""
    SELECT
        person_id,
        gender,
        age,
        age_group,
        primary_cancer_type,
        cancer_types,
        cancer_type_count,
        earliest_diagnosis_date,
        total_paid,
        medical_paid,
        pharmacy_paid,
        inpatient_paid,
        outpatient_paid,
        emergency_paid,
        office_paid,
        spend_bucket
    FROM oncology.oncology__patient_summary
    {where_clause}
    ORDER BY total_paid DESC
""")

st.dataframe(
    df_patients,
    use_container_width=True,
    height=400,
    column_config={
        "total_paid": st.column_config.NumberColumn("Total Paid", format="$%.2f"),
        "medical_paid": st.column_config.NumberColumn("Medical Paid", format="$%.2f"),
        "pharmacy_paid": st.column_config.NumberColumn("Pharmacy Paid", format="$%.2f"),
        "inpatient_paid": st.column_config.NumberColumn("Inpatient", format="$%.2f"),
        "outpatient_paid": st.column_config.NumberColumn("Outpatient", format="$%.2f"),
        "emergency_paid": st.column_config.NumberColumn("ER", format="$%.2f"),
        "office_paid": st.column_config.NumberColumn("Office", format="$%.2f"),
    },
)

st.download_button(
    "Download CSV",
    df_patients.to_csv(index=False),
    "oncology_patients.csv",
    "text/csv",
)

# ── SQL Explorer ──
st.divider()
st.subheader("SQL Explorer")
st.markdown("Query the oncology tables directly. Available tables:")
st.code(
    """oncology.oncology__patient_summary
oncology.oncology__cancer_type_summary
oncology.oncology__cost_by_care_setting
oncology.oncology__spend_bucket_summary
oncology.oncology__int_cancer_cohort
oncology.oncology__int_patient_cost_by_service""",
    language="text",
)

user_sql = st.text_area(
    "Enter SQL",
    value="SELECT * FROM oncology.oncology__cancer_type_summary ORDER BY patient_count DESC",
    height=100,
)

if st.button("Run Query"):
    try:
        result = query(user_sql)
        st.dataframe(result, use_container_width=True)
        st.download_button(
            "Download Result",
            result.to_csv(index=False),
            "query_result.csv",
            "text/csv",
            key="sql_download",
        )
    except Exception as e:
        st.error(f"Query error: {e}")
