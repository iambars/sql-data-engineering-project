
-- =====================================================
-- STEP 3: CREATE FLAT MART
-- =====================================================

DROP SCHEMA IF EXISTS flat_mart CASCADE;

CREATE SCHEMA flat_mart;


-- =====================================================
-- 1. CREATE AND LOAD FLAT JOB POSTINGS
-- =====================================================

CREATE TABLE flat_mart.job_postings AS

SELECT
    -- Job information
    jpf.job_id,
    jpf.job_title_short,
    jpf.job_title,
    jpf.job_location,
    jpf.job_via,
    jpf.job_schedule_type,
    jpf.job_work_from_home,
    jpf.search_location,
    jpf.job_posted_date,
    jpf.job_no_degree_mention,
    jpf.job_health_insurance,
    jpf.job_country,
    jpf.salary_rate,
    jpf.salary_year_avg,
    jpf.salary_hour_avg,

    -- Company information
    cd.company_id,
    cd.name AS company_name,

    -- Skills aggregation
    ARRAY_AGG(
        STRUCT_PACK(
            type := sd.type,
            name := sd.skills
        )
        ORDER BY sd.skills
    ) FILTER (
        WHERE sd.skill_id IS NOT NULL
    ) AS skills_and_types

FROM warehouse.job_postings_fact AS jpf
LEFT JOIN warehouse.company_dim AS cd
    ON jpf.company_id = cd.company_id
LEFT JOIN warehouse.job_skills_bridge AS jsb
    ON jpf.job_id = jsb.job_id
LEFT JOIN warehouse.skills_dim AS sd
    ON jsb.skill_id = sd.skill_id
GROUP BY ALL;


-- =====================================================
-- 2. VALIDATION
-- =====================================================

SELECT
    'Flat Mart Job Postings' AS table_name,
    COUNT(*) AS record_count
FROM flat_mart.job_postings;


-- =====================================================
-- 3. SAMPLE DATA
-- =====================================================

SELECT
    job_id,
    company_name,
    job_title_short,
    job_location,
    job_country,
    salary_year_avg,
    job_work_from_home,
    skills_and_types
FROM flat_mart.job_postings
LIMIT 10;
