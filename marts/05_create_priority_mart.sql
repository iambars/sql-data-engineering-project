
-- =====================================================
-- STEP 5: CREATE PRIORITY MART
-- =====================================================

DROP SCHEMA IF EXISTS priority_mart CASCADE;

CREATE SCHEMA priority_mart;


-- =====================================================
-- 1. PRIORITY ROLES DIMENSION
-- =====================================================

CREATE TABLE priority_mart.priority_roles (
    role_id INTEGER PRIMARY KEY,
    role_name VARCHAR NOT NULL UNIQUE,
    priority_lvl INTEGER NOT NULL
);

INSERT INTO priority_mart.priority_roles (
    role_id,
    role_name,
    priority_lvl
)

VALUES
    (1, 'Data Engineer', 2),
    (2, 'Senior Data Engineer', 1),
    (3, 'Software Engineer', 3);


-- =====================================================
-- 2. PRIORITY JOBS SNAPSHOT
-- =====================================================

CREATE TABLE priority_mart.priority_jobs_snapshot (
    job_id INTEGER PRIMARY KEY,

    job_title_short VARCHAR,
    company_name VARCHAR,

    job_posted_date TIMESTAMP,
    salary_year_avg DOUBLE,

    priority_lvl INTEGER NOT NULL,

    updated_at TIMESTAMP NOT NULL
);


-- =====================================================
-- 3. INITIAL SNAPSHOT LOAD
-- =====================================================

INSERT INTO priority_mart.priority_jobs_snapshot (
    job_id,
    job_title_short,
    company_name,
    job_posted_date,
    salary_year_avg,
    priority_lvl,
    updated_at
)

SELECT
    jpf.job_id,
    jpf.job_title_short,
    cd.name AS company_name,
    jpf.job_posted_date,
    jpf.salary_year_avg,
    pr.priority_lvl,
    CURRENT_TIMESTAMP

FROM warehouse.job_postings_fact jpf

LEFT JOIN warehouse.company_dim cd
    ON jpf.company_id = cd.company_id

INNER JOIN priority_mart.priority_roles pr
    ON jpf.job_title_short = pr.role_name;


-- =====================================================
-- 4. VALIDATION
-- =====================================================

SELECT
    'Priority Roles' AS table_name,
    COUNT(*) AS record_count
FROM priority_mart.priority_roles

UNION ALL

SELECT
    'Priority Jobs Snapshot',
    COUNT(*)
FROM priority_mart.priority_jobs_snapshot;


-- =====================================================
-- 5. SAMPLE ANALYTICS
-- =====================================================

SELECT
    job_title_short,
    COUNT(*) AS job_count,
    MIN(priority_lvl) AS priority_lvl,
    MIN(updated_at) AS updated_at

FROM priority_mart.priority_jobs_snapshot

GROUP BY job_title_short

ORDER BY job_count DESC;
