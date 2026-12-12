
-- =====================================================
-- STEP 2: INGEST, STAGE AND LOAD DATA
-- =====================================================

-- =====================================================
-- 1. RAW DATA INGESTION
-- =====================================================

SELECT '=== INGESTING RAW DATA ===' AS status;

CREATE OR REPLACE TABLE raw.company_source AS
SELECT *
FROM read_csv(
    'https://storage.googleapis.com/sql_de/company_dim.csv',
    AUTO_DETECT = TRUE
);

CREATE OR REPLACE TABLE raw.skills_source AS
SELECT *
FROM read_csv(
    'https://storage.googleapis.com/sql_de/skills_dim.csv',
    AUTO_DETECT = TRUE
);

CREATE OR REPLACE TABLE raw.job_postings_source AS
SELECT *
FROM read_csv(
    'https://storage.googleapis.com/sql_de/job_postings_fact.csv',
    AUTO_DETECT = TRUE
);

CREATE OR REPLACE TABLE raw.job_skills_source AS
SELECT *
FROM read_csv(
    'https://storage.googleapis.com/sql_de/skills_job_dim.csv',
    AUTO_DETECT = TRUE
);


-- =====================================================
-- 2. STAGING / DATA STANDARDIZATION
-- =====================================================

SELECT '=== PREPARING STAGING TABLES ===' AS status;


-- Company staging
CREATE OR REPLACE TABLE staging.company AS
SELECT
    TRY_CAST(company_id AS INTEGER) AS company_id,
    NULLIF(TRIM(name), '') AS name,
    link,
    link_google,
    thumbnail
FROM raw.company_source
WHERE TRY_CAST(company_id AS INTEGER) IS NOT NULL
  AND NULLIF(TRIM(name), '') IS NOT NULL;


-- Skills staging
CREATE OR REPLACE TABLE staging.skills AS
SELECT
    TRY_CAST(skill_id AS INTEGER) AS skill_id,
    NULLIF(TRIM(skills), '') AS skills,
    type
FROM raw.skills_source
WHERE TRY_CAST(skill_id AS INTEGER) IS NOT NULL
  AND NULLIF(TRIM(skills), '') IS NOT NULL;


-- Job postings staging
CREATE OR REPLACE TABLE staging.job_postings AS
SELECT
    TRY_CAST(job_id AS INTEGER) AS job_id,
    TRY_CAST(company_id AS INTEGER) AS company_id,

    NULLIF(TRIM(job_title_short), '') AS job_title_short,
    NULLIF(TRIM(job_title), '') AS job_title,

    job_location,
    job_via,
    job_schedule_type,

    TRY_CAST(job_work_from_home AS BOOLEAN)
        AS job_work_from_home,

    search_location,

    TRY_CAST(job_posted_date AS TIMESTAMP)
        AS job_posted_date,

    TRY_CAST(job_no_degree_mention AS BOOLEAN)
        AS job_no_degree_mention,

    TRY_CAST(job_health_insurance AS BOOLEAN)
        AS job_health_insurance,

    job_country,

    salary_rate,

    TRY_CAST(salary_year_avg AS DOUBLE)
        AS salary_year_avg,

    TRY_CAST(salary_hour_avg AS DOUBLE)
        AS salary_hour_avg

FROM raw.job_postings_source
WHERE TRY_CAST(job_id AS INTEGER) IS NOT NULL;


-- Job skills staging
CREATE OR REPLACE TABLE staging.job_skills AS
SELECT
    TRY_CAST(skill_id AS INTEGER) AS skill_id,
    TRY_CAST(job_id AS INTEGER) AS job_id
FROM raw.job_skills_source
WHERE TRY_CAST(skill_id AS INTEGER) IS NOT NULL
  AND TRY_CAST(job_id AS INTEGER) IS NOT NULL;


-- =====================================================
-- 3. LOAD WAREHOUSE DIMENSIONS
-- =====================================================

SELECT '=== LOADING COMPANY DIMENSION ===' AS status;

INSERT INTO warehouse.company_dim
SELECT *
FROM staging.company;


SELECT '=== LOADING SKILLS DIMENSION ===' AS status;

INSERT INTO warehouse.skills_dim
SELECT *
FROM staging.skills;


-- =====================================================
-- 4. LOAD WAREHOUSE FACT TABLE
-- =====================================================

SELECT '=== LOADING JOB POSTINGS FACT ===' AS status;

INSERT INTO warehouse.job_postings_fact
SELECT
    s.job_id,
    s.company_id,
    s.job_title_short,
    s.job_title,
    s.job_location,
    s.job_via,
    s.job_schedule_type,
    s.job_work_from_home,
    s.search_location,
    s.job_posted_date,
    s.job_no_degree_mention,
    s.job_health_insurance,
    s.job_country,
    s.salary_rate,
    s.salary_year_avg,
    s.salary_hour_avg
FROM staging.job_postings s
WHERE s.company_id IS NULL
   OR EXISTS (
       SELECT 1
       FROM warehouse.company_dim c
       WHERE c.company_id = s.company_id
   );


-- =====================================================
-- 5. LOAD JOB SKILLS BRIDGE
-- =====================================================

SELECT '=== LOADING JOB SKILLS BRIDGE ===' AS status;

INSERT INTO warehouse.job_skills_bridge
SELECT DISTINCT
    s.skill_id,
    s.job_id
FROM staging.job_skills s
INNER JOIN warehouse.skills_dim sd
    ON s.skill_id = sd.skill_id
INNER JOIN warehouse.job_postings_fact jpf
    ON s.job_id = jpf.job_id;


-- =====================================================
-- 6. LOAD AUDIT SUMMARY
-- =====================================================

SELECT
    'RAW' AS layer,
    'company_source' AS table_name,
    COUNT(*) AS record_count
FROM raw.company_source

UNION ALL

SELECT
    'STAGING',
    'company',
    COUNT(*)
FROM staging.company

UNION ALL

SELECT
    'WAREHOUSE',
    'company_dim',
    COUNT(*)
FROM warehouse.company_dim

UNION ALL

SELECT
    'WAREHOUSE',
    'skills_dim',
    COUNT(*)
FROM warehouse.skills_dim

UNION ALL

SELECT
    'WAREHOUSE',
    'job_postings_fact',
    COUNT(*)
FROM warehouse.job_postings_fact

UNION ALL

SELECT
    'WAREHOUSE',
    'job_skills_bridge',
    COUNT(*)
FROM warehouse.job_skills_bridge;


-- =====================================================
-- 7. SAMPLE DATA
-- =====================================================

SELECT '=== JOB POSTINGS SAMPLE ===' AS status;

SELECT *
FROM warehouse.job_postings_fact
LIMIT 5;
