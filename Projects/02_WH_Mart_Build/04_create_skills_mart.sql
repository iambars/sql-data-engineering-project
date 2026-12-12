
-- =====================================================
-- STEP 4: CREATE SKILLS DEMAND MART
-- =====================================================

DROP SCHEMA IF EXISTS skills_mart CASCADE;

CREATE SCHEMA skills_mart;


-- =====================================================
-- 1. SKILL DIMENSION
-- =====================================================

CREATE TABLE skills_mart.dim_skill (
    skill_id INTEGER PRIMARY KEY,
    skills VARCHAR NOT NULL,
    type VARCHAR
);

INSERT INTO skills_mart.dim_skill
SELECT
    skill_id,
    skills,
    type
FROM warehouse.skills_dim;


-- =====================================================
-- 2. MONTH DIMENSION
-- =====================================================

CREATE TABLE skills_mart.dim_date_month (
    month_start_date DATE PRIMARY KEY,
    year INTEGER,
    month INTEGER,
    quarter INTEGER,
    quarter_name VARCHAR,
    year_quarter VARCHAR
);

INSERT INTO skills_mart.dim_date_month (
    month_start_date,
    year,
    month,
    quarter,
    quarter_name,
    year_quarter
)

SELECT DISTINCT
    DATE_TRUNC('month', job_posted_date)::DATE,
    EXTRACT(YEAR FROM job_posted_date)::INTEGER,
    EXTRACT(MONTH FROM job_posted_date)::INTEGER,
    EXTRACT(QUARTER FROM job_posted_date)::INTEGER,

    'Q' || EXTRACT(QUARTER FROM job_posted_date)::VARCHAR,

    EXTRACT(YEAR FROM job_posted_date)::VARCHAR
        || '-Q'
        || EXTRACT(QUARTER FROM job_posted_date)::VARCHAR

FROM warehouse.job_postings_fact

WHERE job_posted_date IS NOT NULL;


-- =====================================================
-- 3. SKILL DEMAND FACT TABLE
-- =====================================================

CREATE TABLE skills_mart.fact_skill_demand_monthly (
    skill_id INTEGER,
    month_start_date DATE,
    job_title_short VARCHAR,

    postings_count INTEGER,

    remote_postings_count INTEGER,
    remote_known_count INTEGER,

    health_insurance_postings_count INTEGER,
    health_insurance_known_count INTEGER,

    no_degree_mention_count INTEGER,
    degree_mention_known_count INTEGER,

    PRIMARY KEY (
        skill_id,
        month_start_date,
        job_title_short
    ),

    FOREIGN KEY (skill_id)
        REFERENCES skills_mart.dim_skill(skill_id),

    FOREIGN KEY (month_start_date)
        REFERENCES skills_mart.dim_date_month(month_start_date)
);


-- =====================================================
-- 4. PREPARE AND AGGREGATE DATA
-- =====================================================

INSERT INTO skills_mart.fact_skill_demand_monthly

WITH job_postings_prepared AS (
    SELECT
        jsb.skill_id,

        DATE_TRUNC(
            'month',
            jpf.job_posted_date
        )::DATE AS month_start_date,

        jpf.job_title_short,

        jpf.job_work_from_home,
        jpf.job_health_insurance,
        jpf.job_no_degree_mention

    FROM warehouse.job_postings_fact jpf

    INNER JOIN warehouse.job_skills_bridge jsb
        ON jpf.job_id = jsb.job_id
        
    WHERE jpf.job_posted_date IS NOT NULL
      AND jpf.job_title_short IS NOT NULL
)

SELECT
    skill_id,
    month_start_date,
    job_title_short,

    COUNT(*) AS postings_count,

    -- Remote jobs
    SUM(
        CASE
            WHEN job_work_from_home IS TRUE THEN 1
            ELSE 0
        END
    ) AS remote_postings_count,

    COUNT(job_work_from_home) AS remote_known_count,

    -- Health insurance
    SUM(
        CASE
            WHEN job_health_insurance IS TRUE THEN 1
            ELSE 0
        END
    ) AS health_insurance_postings_count,

    COUNT(job_health_insurance) AS health_insurance_known_count,

    -- Degree mention
    SUM(
        CASE
            WHEN job_no_degree_mention IS TRUE THEN 1
            ELSE 0
        END
    ) AS no_degree_mention_count,

    COUNT(job_no_degree_mention) AS degree_mention_known_count

FROM job_postings_prepared

GROUP BY
    skill_id,
    month_start_date,
    job_title_short;


-- =====================================================
-- 5. VALIDATION
-- =====================================================

SELECT
    'Skill Dimension' AS table_name,
    COUNT(*) AS record_count
FROM skills_mart.dim_skill

UNION ALL

SELECT
    'Date Dimension',
    COUNT(*)
FROM skills_mart.dim_date_month

UNION ALL

SELECT
    'Skill Demand Fact',
    COUNT(*)
FROM skills_mart.fact_skill_demand_monthly;


-- =====================================================
-- 6. SAMPLE ANALYTICS
-- =====================================================

SELECT
    fsdm.skill_id,
    ds.skills,
    ds.type AS skill_type,

    fsdm.job_title_short,
    fsdm.month_start_date,

    fsdm.postings_count,

    fsdm.remote_postings_count,
    fsdm.remote_known_count,

    CASE
        WHEN fsdm.remote_known_count > 0
        THEN
            fsdm.remote_postings_count::DOUBLE
            / fsdm.remote_known_count
        ELSE NULL
    END AS remote_share,

    fsdm.health_insurance_postings_count,
    fsdm.no_degree_mention_count

FROM skills_mart.fact_skill_demand_monthly fsdm

INNER JOIN skills_mart.dim_skill ds
    ON fsdm.skill_id = ds.skill_id

ORDER BY
    fsdm.postings_count DESC,
    fsdm.month_start_date DESC

LIMIT 10;
