
-- =====================================================
-- STEP 7: CREATE COMPANY PROSPECTING MART
-- =====================================================

DROP SCHEMA IF EXISTS company_mart CASCADE;

CREATE SCHEMA company_mart;


-- =====================================================
-- 1. COMPANY DIMENSION
-- =====================================================

CREATE TABLE company_mart.dim_company (
    company_id INTEGER PRIMARY KEY,
    company_name VARCHAR NOT NULL
);

INSERT INTO company_mart.dim_company
SELECT
    company_id,
    name
FROM warehouse.company_dim;


-- =====================================================
-- 2. JOB TITLE SHORT DIMENSION
-- =====================================================

CREATE TABLE company_mart.dim_job_title_short (
    job_title_short_id INTEGER PRIMARY KEY,
    job_title_short VARCHAR NOT NULL UNIQUE
);

INSERT INTO company_mart.dim_job_title_short
SELECT
    ROW_NUMBER() OVER (
        ORDER BY job_title_short
    )::INTEGER AS job_title_short_id,

    job_title_short
FROM (
    SELECT DISTINCT job_title_short
    FROM warehouse.job_postings_fact
    WHERE job_title_short IS NOT NULL
);


-- =====================================================
-- 3. DETAILED JOB TITLE DIMENSION
-- =====================================================

CREATE TABLE company_mart.dim_job_title (
    job_title_id INTEGER PRIMARY KEY,
    job_title_short_id INTEGER NOT NULL,
    job_title VARCHAR NOT NULL,

    FOREIGN KEY (job_title_short_id)
        REFERENCES company_mart.dim_job_title_short(
            job_title_short_id
        ),

    UNIQUE (job_title_short_id, job_title)
);


INSERT INTO company_mart.dim_job_title (
    job_title_id,
    job_title_short_id,
    job_title
)
SELECT
    ROW_NUMBER() OVER (
        ORDER BY
            job_title_short_id,
            job_title
    )::INTEGER AS job_title_id,

    job_title_short_id,
    job_title
FROM (
    SELECT DISTINCT
        djs.job_title_short_id,
        jpf.job_title
    FROM warehouse.job_postings_fact jpf
    INNER JOIN company_mart.dim_job_title_short djs
        ON jpf.job_title_short = djs.job_title_short
    WHERE jpf.job_title IS NOT NULL
);


-- =====================================================
-- 4. LOCATION DIMENSION
-- =====================================================

CREATE TABLE company_mart.dim_location (
    location_id INTEGER PRIMARY KEY,

    job_country VARCHAR NOT NULL,
    job_location VARCHAR NOT NULL,

    UNIQUE (job_country, job_location)
);


INSERT INTO company_mart.dim_location (
    location_id,
    job_country,
    job_location
)
SELECT
    ROW_NUMBER() OVER (
        ORDER BY job_country, job_location
    )::INTEGER AS location_id,

    job_country,
    job_location
FROM (
    SELECT DISTINCT
        job_country,
        job_location
    FROM warehouse.job_postings_fact
    WHERE job_country IS NOT NULL
      AND job_location IS NOT NULL

);


-- =====================================================
-- 5. MONTH DATE DIMENSION
-- =====================================================

CREATE TABLE company_mart.dim_date_month (
    month_start_date DATE PRIMARY KEY,

    year INTEGER,
    month INTEGER,
    quarter INTEGER,

    year_quarter VARCHAR
);


INSERT INTO company_mart.dim_date_month
SELECT DISTINCT
    DATE_TRUNC('month', job_posted_date)::DATE
        AS month_start_date,

    EXTRACT(YEAR FROM job_posted_date)::INTEGER
        AS year,

    EXTRACT(MONTH FROM job_posted_date)::INTEGER
        AS month,

    EXTRACT(QUARTER FROM job_posted_date)::INTEGER
        AS quarter,

    EXTRACT(YEAR FROM job_posted_date)::VARCHAR
        || '-Q'
        || EXTRACT(QUARTER FROM job_posted_date)::VARCHAR
        AS year_quarter
FROM warehouse.job_postings_fact
WHERE job_posted_date IS NOT NULL;


-- =====================================================
-- 6. COMPANY HIRING FACT TABLE
-- =====================================================

-- Grain:
-- company_id
-- + job_title_id
-- + location_id
-- + month_start_date

CREATE TABLE company_mart.fact_company_hiring_monthly (
    company_id INTEGER NOT NULL,
    job_title_id INTEGER NOT NULL,
    location_id INTEGER NOT NULL,
    month_start_date DATE NOT NULL,

    postings_count INTEGER,

    median_salary_year DOUBLE,
    min_salary_year DOUBLE,
    max_salary_year DOUBLE,

    remote_share DOUBLE,
    health_insurance_share DOUBLE,
    no_degree_mention_share DOUBLE,

    PRIMARY KEY (
        company_id,
        job_title_id,
        location_id,
        month_start_date
    ),

    FOREIGN KEY (company_id)
        REFERENCES company_mart.dim_company(company_id),
    FOREIGN KEY (job_title_id)
        REFERENCES company_mart.dim_job_title(job_title_id),
    FOREIGN KEY (location_id)
        REFERENCES company_mart.dim_location(location_id),
    FOREIGN KEY (month_start_date)
        REFERENCES company_mart.dim_date_month(month_start_date)
);


-- =====================================================
-- 7. PREPARE AND AGGREGATE FACT DATA
-- =====================================================

INSERT INTO company_mart.fact_company_hiring_monthly

WITH job_postings_prepared AS (
    SELECT
        jpf.company_id,
        djt.job_title_id,
        dl.location_id,

        DATE_TRUNC(
            'month',
            jpf.job_posted_date
        )::DATE AS month_start_date,

        jpf.salary_year_avg,

        jpf.job_work_from_home,
        jpf.job_health_insurance,
        jpf.job_no_degree_mention
    FROM warehouse.job_postings_fact jpf

    INNER JOIN company_mart.dim_job_title_short djs
        ON jpf.job_title_short = djs.job_title_short
    INNER JOIN company_mart.dim_job_title djt
        ON djs.job_title_short_id = djt.job_title_short_id
        AND jpf.job_title = djt.job_title
    INNER JOIN company_mart.dim_location dl
        ON jpf.job_country = dl.job_country
        AND jpf.job_location = dl.job_location

    WHERE jpf.company_id IS NOT NULL
        AND jpf.job_posted_date IS NOT NULL
        AND jpf.job_country IS NOT NULL
        AND jpf.job_location IS NOT NULL
)

SELECT
    company_id,
    job_title_id,
    location_id,
    month_start_date,

    COUNT(*) AS postings_count,

    MEDIAN(salary_year_avg) AS median_salary_year,
    MIN(salary_year_avg) AS min_salary_year,
    MAX(salary_year_avg) AS max_salary_year,

    -- NULL boolean values are excluded from the average.
    AVG(
        CASE
            WHEN job_work_from_home IS TRUE THEN 1.0
            WHEN job_work_from_home IS FALSE THEN 0.0
            ELSE NULL
        END
    ) AS remote_share,

    AVG(
        CASE
            WHEN job_health_insurance IS TRUE THEN 1.0
            WHEN job_health_insurance IS FALSE THEN 0.0
            ELSE NULL
        END
    ) AS health_insurance_share,

    AVG(
        CASE
            WHEN job_no_degree_mention IS TRUE THEN 1.0
            WHEN job_no_degree_mention IS FALSE THEN 0.0
            ELSE NULL
        END
    ) AS no_degree_mention_share

FROM job_postings_prepared

GROUP BY
    company_id,
    job_title_id,
    location_id,
    month_start_date;


-- =====================================================
-- 8. VALIDATION
-- =====================================================

SELECT
    'Company Dimension' AS table_name,
    COUNT(*) AS record_count
FROM company_mart.dim_company

UNION ALL

SELECT
    'Job Title Short Dimension',
    COUNT(*)
FROM company_mart.dim_job_title_short

UNION ALL

SELECT
    'Job Title Dimension',
    COUNT(*)
FROM company_mart.dim_job_title

UNION ALL

SELECT
    'Location Dimension',
    COUNT(*)
FROM company_mart.dim_location

UNION ALL

SELECT
    'Date Dimension',
    COUNT(*)
FROM company_mart.dim_date_month

UNION ALL

SELECT
    'Company Hiring Fact',
    COUNT(*)
FROM company_mart.fact_company_hiring_monthly;

-- =====================================================
-- 9. SAMPLE FACT AND DIMENSION TABLES
-- =====================================================

SELECT '=== Company Dimension ===' AS info;
SELECT * FROM company_mart.dim_company
LIMIT 10;

SELECT '=== Job Title Short Dimension ===' AS info;
SELECT * FROM company_mart.dim_job_title_short
LIMIT 10;

SELECT '=== Job Title Dimension ===' AS info;
SELECT * FROM company_mart.dim_job_title
LIMIT 10;

SELECT '=== Location Dimension ===' AS info;
SELECT * FROM company_mart.dim_location
LIMIT 10;

SELECT '=== Date Dimension ===' AS info;
SELECT * FROM company_mart.dim_date_month
LIMIT 10;

SELECT '=== Company Hiring Fact ===' AS info;
SELECT * FROM company_mart.fact_company_hiring_monthly
LIMIT 10;

-- =====================================================
-- 10. SAMPLE COMPANY HIRING ANALYTICS
-- =====================================================

SELECT
    dc.company_name,

    djs.job_title_short,
    djt.job_title,

    dl.job_country,
    dl.job_location,

    dd.month_start_date,

    fchm.postings_count,

    fchm.median_salary_year,
    fchm.min_salary_year,
    fchm.max_salary_year,

    fchm.remote_share,
    fchm.health_insurance_share,
    fchm.no_degree_mention_share

FROM company_mart.fact_company_hiring_monthly fchm

INNER JOIN company_mart.dim_company dc
    ON fchm.company_id = dc.company_id

INNER JOIN company_mart.dim_job_title djt
    ON fchm.job_title_id = djt.job_title_id

INNER JOIN company_mart.dim_job_title_short djs
    ON djt.job_title_short_id = djs.job_title_short_id

INNER JOIN company_mart.dim_location dl
    ON fchm.location_id = dl.location_id

INNER JOIN company_mart.dim_date_month dd
    ON fchm.month_start_date = dd.month_start_date

ORDER BY
    fchm.postings_count DESC,
    fchm.median_salary_year DESC
LIMIT 10;
