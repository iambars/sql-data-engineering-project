
-- =====================================================
-- STEP 6: UPDATE PRIORITY MART
-- Incremental Snapshot Synchronization
-- =====================================================


-- =====================================================
-- 1. UPDATE EXISTING PRIORITY
-- =====================================================

UPDATE priority_mart.priority_roles
SET priority_lvl = 1
WHERE role_name = 'Data Engineer';


-- =====================================================
-- 2. UPSERT NEW PRIORITY ROLE
-- =====================================================

INSERT INTO priority_mart.priority_roles (
    role_id,
    role_name,
    priority_lvl
)
VALUES (4, 'Data Scientist', 2 )

ON CONFLICT (role_id)
DO UPDATE SET
    role_name = EXCLUDED.role_name,
    priority_lvl = EXCLUDED.priority_lvl;


-- =====================================================
-- 3. CREATE SOURCE TABLE
-- =====================================================

CREATE OR REPLACE TEMP TABLE src_priority_jobs AS
SELECT
    jpf.job_id,
    jpf.job_title_short,
    cd.name AS company_name,
    jpf.job_posted_date,
    jpf.salary_year_avg,
    pr.priority_lvl,
    CURRENT_TIMESTAMP AS updated_at

FROM warehouse.job_postings_fact jpf

LEFT JOIN warehouse.company_dim cd
    ON jpf.company_id = cd.company_id

INNER JOIN priority_mart.priority_roles pr
    ON jpf.job_title_short = pr.role_name;


-- =====================================================
-- 4. MERGE SOURCE INTO SNAPSHOT
-- =====================================================

MERGE INTO priority_mart.priority_jobs_snapshot AS tgt

USING src_priority_jobs AS src

ON tgt.job_id = src.job_id

-- Update existing records when relevant attributes change.
WHEN MATCHED AND (
       tgt.job_title_short IS DISTINCT FROM src.job_title_short
    OR tgt.company_name IS DISTINCT FROM src.company_name
    OR tgt.job_posted_date IS DISTINCT FROM src.job_posted_date
    OR tgt.salary_year_avg IS DISTINCT FROM src.salary_year_avg
    OR tgt.priority_lvl IS DISTINCT FROM src.priority_lvl
)
THEN UPDATE SET
    job_title_short = src.job_title_short,
    company_name = src.company_name,
    job_posted_date = src.job_posted_date,
    salary_year_avg = src.salary_year_avg,
    priority_lvl = src.priority_lvl,
    updated_at = src.updated_at

-- Insert new records.
WHEN NOT MATCHED THEN
    INSERT (
        job_id,
        job_title_short,
        company_name,
        job_posted_date,
        salary_year_avg,
        priority_lvl,
        updated_at
    )
    VALUES (
        src.job_id,
        src.job_title_short,
        src.company_name,
        src.job_posted_date,
        src.salary_year_avg,
        src.priority_lvl,
        src.updated_at
    )

-- Delete records no longer in the source.
WHEN NOT MATCHED BY SOURCE THEN
    DELETE;


-- =====================================================
-- 5. VALIDATION
-- =====================================================

SELECT * 
FROM priority_mart.priority_roles;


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
-- 6. SAMPLE ANALYTICS
-- =====================================================

SELECT
    job_title_short,
    COUNT(*) AS job_count,
    MIN(priority_lvl) AS priority_lvl,
    MAX(updated_at) AS last_updated_at

FROM priority_mart.priority_jobs_snapshot
GROUP BY job_title_short
ORDER BY job_count DESC;
