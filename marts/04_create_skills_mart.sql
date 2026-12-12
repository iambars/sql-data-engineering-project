-- Step 4: Mart - Create Skills Mart
-- .read 04_create_skills_mart.sql

-- Drop existing mart schema if it exists (for idempotency)
DROP SCHEMA IF EXISTS skills_mart CASCADE;

CREATE SCHEMA skills_mart;

-- 1. Skills dimension
SELECT '=== Loading Skills Dim for Skills Mart ===' AS info;
CREATE OR REPLACE TABLE skills_mart.dim_skill (
    skill_id INTEGER PRIMARY KEY,
    skills VARCHAR,
    type VARCHAR
);

INSERT INTO skills_mart.dim_skill(skill_id, skills, type)
SELECT 
    skill_id, 
    skills, 
    type
FROM skills_dim;

-- 2. Month-level date dimension (enhanced with quarter and other attributes)
SELECT '=== Loading Date Dim for Skills Mart ===' AS info;
CREATE OR REPLACE TABLE skills_mart.dim_date_month (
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
    DATE_TRUNC('month', job_posted_date)::DATE AS month_start_date,
    EXTRACT(year FROM job_posted_date) AS year,
    EXTRACT(month FROM job_posted_date) AS month,
    EXTRACT(quarter FROM job_posted_date) AS quarter,

    -- Quarter name
    'Q' || CAST(EXTRACT(quarter FROM job_posted_date) AS VARCHAR) AS quarter_name,
    -- Year-Quarter combination
    CAST(EXTRACT(year FROM job_posted_date) AS VARCHAR) || '-Q' || 
    CAST(EXTRACT(quarter FROM job_posted_date) AS VARCHAR) AS year_quarter
FROM job_postings_fact
WHERE job_posted_date IS NOT NULL;

-- 3. Create fact TABLE
SELECT '=== Loading Skills Fact Table for Skills Mart ===' AS info;
CREATE OR REPLACE TABLE skills_mart.fact_skill_demand_monthly (
    skill_id INTEGER,
    month_start_date DATE,
    job_title_short VARCHAR,
    postings_count INTEGER,
    remote_postings_count INTEGER,
    health_insurance_postings_count INTEGER,
    no_degree_mention_count INTEGER,
    PRIMARY KEY (skill_id, month_start_date, job_title_short),
    FOREIGN KEY (skill_id) REFERENCES skills_mart.dim_skill(skill_id),
    FOREIGN KEY (month_start_date) REFERENCES skills_mart.dim_date_month(month_start_date)
);

INSERT INTO skills_mart.fact_skill_demand_monthly (
    skill_id,
    month_start_date,
    job_title_short,
    postings_count,
    remote_postings_count,
    health_insurance_postings_count,
    no_degree_mention_count
)
WITH job_postings_prepared AS (
    SELECT 
        sjd.skill_id,
        DATE_TRUNC('month', jpf.job_posted_date)::DATE AS month_start_date,
        jpf.job_title_short,

        -- Convert boolean flags to numeric value(1 or 0)
        CASE WHEN jpf.job_work_from_home = TRUE THEN 1 ELSE 0 END AS is_remote,
        CASE WHEN jpf.job_health_insurance = TRUE THEN 1 ELSE 0 END AS has_health_insurance,
        CASE WHEN jpf.job_no_degree_mention = TRUE THEN 1 ELSE 0 END AS no_degree_mention
    FROM 
        job_postings_fact AS jpf
    INNER JOIN 
        skills_job_dim AS sjd 
        ON jpf.job_id = sjd.job_id
    WHERE 
        jpf.job_posted_date IS NOT NULL
)
SELECT 
    skill_id, 
    month_start_date, 
    job_title_short,

    COUNT(*) AS postings_count,
    SUM(is_remote) remote_postings_count,
    SUM(has_health_insurance) AS health_insurance_postings_count,
    SUM(no_degree_mention) AS no_degree_mention_count
FROM 
    job_postings_prepared
GROUP BY
    skill_id, 
    month_start_date,
    job_title_short;


-- Verify mart was created
SELECT 'Skill Dimension' AS table_name, COUNT(*) AS record_count
FROM skills_mart.dim_skill
UNION ALL 
SELECT 'Date Month Dimension', COUNT(*) FROM skills_mart.dim_date_month
UNION ALL 
SELECT 'Skill Demand Fact', COUNT(*) FROM skills_mart.fact_skill_demand_monthly;

-- Show sample date from each table
SELECT '=== Skill Dimension Sample ===' AS info;
SELECT * FROM skills_mart.dim_skill LIMIT 10;

SELECT '=== Date Month Dimension Sample ===' AS info;
SELECT * FROM skills_mart.dim_date_month ORDER BY month_start_date DESC LIMIT 10;

SELECT '=== Skill Demand Fact Sample ===' AS info;
SELECT 
    fsdm.skill_id,
    ds.skills,
    ds.type AS skill_type,
    fsdm.job_title_short,
    fsdm.month_start_date,
    fsdm.postings_count,
    fsdm.remote_postings_count,
    fsdm.health_insurance_postings_count,
    fsdm.no_degree_mention_count,
    -- Calculate derived metrics (ratios) from additive measures
    CASE 
        WHEN fsdm.postings_count > 0 
        THEN fsdm.remote_postings_count::DOUBLE / fsdm.postings_count 
        ELSE 0.0 
    END AS remote_share
FROM skills_mart.fact_skill_demand_monthly AS fsdm
JOIN skills_mart.dim_skill AS ds 
    ON fsdm.skill_id = ds.skill_id
ORDER BY fsdm.postings_count DESC, fsdm.month_start_date DESC
LIMIT 10;


