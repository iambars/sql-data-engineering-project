-- Step 7: Mart - Create company prospecting mart (dimensional mart)

-- Drop existing mart schema if it exists (for idempotency)
DROP SCHEMA IF EXISTS company_mart CASCADE;

CREATE SCHEMA company_mart;

/*
    === CREATE DIMENSION TABLES ===
*/

-- 1. Create Company dim table
CREATE TABLE company_mart.dim_company (
    company_id INTEGER PRIMARY KEY,
    company_name VARCHAR
);

INSERT INTO company_mart.dim_company (company_id, company_name)
SELECT 
    company_id,
    name AS company_name
FROM company_dim;

-- 2. Create job title short dimension table (distinct dob_title_short values with IDs)
SELECT '=== Create and Loading dimension table (with id) for Job Title ===' AS info;
CREATE TABLE company_mart.dim_job_title_short (
    job_title_short_id INTEGER PRIMARY KEY,
    job_title_short VARCHAR
);

INSERT INTO company_mart.dim_job_title_short(job_title_short_id, job_title_short)
WITH distinct_titles AS (
    SELECT DISTINCT job_title_short
    FROM job_postings_fact
    WHERE job_title_short IS NOT NULL
),
numbered_titles AS (
    SELECT 
        t1.job_title_short,
        COUNT(t2.job_title_short) + 1 AS job_title_short_id
    FROM distinct_titles t1
    LEFT JOIN distinct_titles t2 
        ON t2.job_title_short < t1.job_title_short
    GROUP BY t1.job_title_short
)
SELECT 
    job_title_short_id,
    job_title_short
FROM numbered_titles
ORDER BY job_title_short;

-- 2b. Create Job title dimension (distinct job_title values with IDs)
SELECT '=== Create and Load Job title dimension table ===' AS info;
CREATE TABLE company_mart.dim_job_title (
    job_title_id INTEGER PRIMARY KEY,
    job_title VARCHAR
);

INSERT INTO company_mart.dim_job_title (job_title_id, job_title)
WITH distinct_titles AS (
    SELECT DISTINCT job_title
    FROM job_postings_fact
    WHERE job_title IS NOT NULL
),
numbered_titles AS (
    SELECT 
        t1.job_title,
        COUNT(t2.job_title) + 1 AS job_title_id
    FROM distinct_titles t1
    LEFT JOIN distinct_titles AS t2 
        ON t2.job_title < t1.job_title
    GROUP BY t1.job_title
)
SELECT 
    job_title_id,
    job_title
FROM numbered_titles
ORDER BY job_title;

-- 3. Location dimension (unique location/country combinations)
SELECT '=== Create and Load Location Dimension Table ===' AS info;
CREATE TABLE company_mart.dim_location (
    location_id INTEGER PRIMARY KEY,
    job_country VARCHAR,
    job_location VARCHAR
);

INSERT INTO company_mart.dim_location (location_id, job_country, job_location)
WITH distinct_location AS (
    SELECT DISTINCT 
        job_country,
        job_location
    FROM job_postings_fact
    WHERE job_country IS NOT NULL AND
        job_location IS NOT NULL
),
numbered_locations AS (
    SELECT 
        loc_1.job_country,
        loc_1.job_location,
        COUNT(loc_2.job_country) + 1 AS location_id
    FROM distinct_location AS loc_1
    LEFT JOIN distinct_location AS loc_2
        ON (loc_2.job_country < loc_1.job_country) 
        OR (loc_2.job_country = loc_1.job_country AND loc_2.job_location < loc_1.job_location)
    GROUP BY loc_1.job_country, loc_1.job_location
)
SELECT 
    location_id,
    job_country,
    job_location
FROM numbered_locations
ORDER BY job_country, job_location;

-- 4. Create Month-level date Dimension
SELECT '=== Create and Load Month Level Dimension Table ===' AS info;
CREATE TABLE company_mart.dim_date_month (
    month_start_date DATE PRIMARY KEY,
    year INTEGER,
    month INTEGER
);

INSERT INTO company_mart.dim_date_month (month_start_date, year, month)
SELECT DISTINCT 
    DATE_TRUNC('month', job_posted_date)::DATE AS month_start_date,
    EXTRACT(year FROM job_posted_date) AS year,
    EXTRACT(month FROM job_posted_date) AS month
FROM job_postings_fact
WHERE job_posted_date IS NOT NULL;

-- 5. Bridge table: Company to Location 
-- Shows which companies hire in which locations
SELECT '=== Create and Load Bridge table between company and location ===' AS info;
CREATE TABLE company_mart.bridge_company_location (
    company_id INTEGER,
    location_id INTEGER,
    PRIMARY KEY (company_id, location_id),
    FOREIGN KEY (company_id) REFERENCES company_mart.dim_company(company_id),
    FOREIGN KEY (location_id) REFERENCES company_mart.dim_location(location_id)
);

INSERT INTO company_mart.bridge_company_location (company_id, location_id)
SELECT DISTINCT
    jpf.company_id,
    loc.location_id
FROM job_postings_fact AS jpf
INNER JOIN company_mart.dim_location AS loc
    ON jpf.job_country = loc.job_country
    AND jpf.job_location = loc.job_location
WHERE jpf.company_id IS NOT NULL;

-- 6. Bridge table: Job Title Short to Job Title (many-to-many)
-- Shows all job_title variations for each job_title_short
SELECT '=== Create and Load Bridge table between job_title_short and job_title ===' AS info;
CREATE TABLE company_mart.bridge_job_title (
    job_title_short_id INTEGER,
    job_title_id INTEGER,
    PRIMARY KEY (job_title_short_id, job_title_id),
    FOREIGN KEY (job_title_short_id) REFERENCES company_mart.dim_job_title_short(job_title_short_id),
    FOREIGN KEY (job_title_id) REFERENCES company_mart.dim_job_title(job_title_id)
);

INSERT INTO company_mart.bridge_job_title (job_title_short_id, job_title_id)
SELECT DISTINCT 
    djs.job_title_short_id,
    djt.job_title_id
FROM job_postings_fact AS jpf
INNER JOIN company_mart.dim_job_title_short AS djs
    ON jpf.job_title_short = djs.job_title_short
INNER JOIN company_mart.dim_job_title AS djt
    ON jpf.job_title = djt.job_title
WHERE jpf.job_title_short IS NOT NULL
    AND jpf.job_title IS NOT NULL;

/*
    === CREATE FACT TABLE ===
*/

-- Grain: company_id + job_title_short_id + job_country + posted_month
SELECT '=== Create and Load Fact Table for companies hiring monthly ===' AS info;
CREATE TABLE company_mart.fact_company_hiring_monthly (
    company_id INTEGER,
    job_title_short_id INTEGER,
    job_country VARCHAR,
    month_start_date DATE,
    postings_count INTEGER,
    median_salary_year DOUBLE,
    min_salary_year DOUBLE,
    max_salary_year DOUBLE,
    remote_share DOUBLE,
    health_insurance_share DOUBLE,
    no_degree_mention_share DOUBLE,

    PRIMARY KEY (company_id, job_title_short_id, job_country, month_start_date),
    FOREIGN KEY (company_id) REFERENCES company_mart.dim_company(company_id),
    FOREIGN KEY (job_title_short_id) REFERENCES company_mart.dim_job_title_short(job_title_short_id),
    FOREIGN KEY (month_start_date) REFERENCES company_mart.dim_date_month(month_start_date)
);

INSERT INTO company_mart.fact_company_hiring_monthly (
    company_id, 
    job_title_short_id,
    job_country,
    month_start_date,
    postings_count,
    median_salary_year,
    min_salary_year,
    max_salary_year,
    remote_share,
    health_insurance_share,
    no_degree_mention_share
)
WITH job_postings_prepared AS (
    SELECT 
        jpf.company_id,
        djs.job_title_short_id,
        jpf.job_country,
        DATE_TRUNC('month', jpf.job_posted_date)::DATE AS month_start_date,
        jpf.salary_year_avg,

        -- Convert boolean flags to numeric values (1.0 or 0.0)
        CASE WHEN jpf.job_work_from_home = TRUE THEN 1.0 ELSE 0.0 END AS is_remote,
        CASE WHEN jpf.job_health_insurance = TRUE THEN 1.0 ELSE 0.0 END AS has_health_insurance,
        CASE WHEN jpf.job_no_degree_mention = TRUE THEN 1.0 ELSE 0.0 END AS no_degree_required
    FROM 
        job_postings_fact AS jpf
    INNER JOIN company_mart.dim_job_title_short AS djs
        ON jpf.job_title_short = djs.job_title_short
    WHERE 
        jpf.company_id IS NOT NULL
        AND jpf.job_posted_date IS NOT NULL
        AND jpf.job_country IS NOT NULL
)
SELECT 
    company_id,
    job_title_short_id,
    job_country,
    month_start_date,
    COUNT(*) AS postings_count,
    MEDIAN(salary_year_avg) AS median_salary_year,
    MIN(salary_year_avg) AS min_salary_year,
    MAX(salary_year_avg) AS max_salary_year,

    AVG(is_remote) AS remote_share,
    AVG(has_health_insurance) AS health_insurance_share,
    AVG(no_degree_required) AS no_degree_mention_share
FROM 
    job_postings_prepared
GROUP BY 
    company_id,
    job_title_short_id,
    job_country,
    month_start_date;

-- Verify mart was created
SELECT 'Company Dimension' AS table_name, COUNT(*) as record_count FROM company_mart.dim_company
UNION ALL
SELECT 'Job Title Short Dimension', COUNT(*) FROM company_mart.dim_job_title_short
UNION ALL
SELECT 'Job Title Dimension', COUNT(*) FROM company_mart.dim_job_title
UNION ALL
SELECT 'Location Dimension', COUNT(*) FROM company_mart.dim_location
UNION ALL
SELECT 'Date Month Dimension', COUNT(*) FROM company_mart.dim_date_month
UNION ALL
SELECT 'Company Location Bridge', COUNT(*) FROM company_mart.bridge_company_location
UNION ALL
SELECT 'Job Title Bridge', COUNT(*) FROM company_mart.bridge_job_title
UNION ALL
SELECT 'Company Hiring Fact', COUNT(*) FROM company_mart.fact_company_hiring_monthly;

-- Show sample data from each table
SELECT '=== Company Dimension Sample ===' AS info;
SELECT * FROM company_mart.dim_company LIMIT 5;

SELECT '=== Job Title Short Dimension Sample ===' AS info;
SELECT * FROM company_mart.dim_job_title_short LIMIT 10;

SELECT '=== Job Title Dimension Sample ===' AS info;
SELECT * FROM company_mart.dim_job_title LIMIT 10;

SELECT '=== Location Dimension Sample ===' AS info;
SELECT * FROM company_mart.dim_location LIMIT 10;

SELECT '=== Date Month Dimension Sample ===' AS info;
SELECT * FROM company_mart.dim_date_month ORDER BY month_start_date DESC LIMIT 10;

SELECT '=== Company Location Bridge Sample ===' AS info;
SELECT 
    bcl.company_id,
    dc.company_name,
    bcl.location_id,
    dl.job_country,
    dl.job_location
FROM company_mart.bridge_company_location bcl
JOIN company_mart.dim_company dc ON bcl.company_id = dc.company_id
JOIN company_mart.dim_location dl ON bcl.location_id = dl.location_id
LIMIT 10;

SELECT '=== Job Title Bridge Sample ===' AS info;
SELECT 
    bjt.job_title_short_id,
    djs.job_title_short,
    bjt.job_title_id,
    djt.job_title
FROM company_mart.bridge_job_title bjt
JOIN company_mart.dim_job_title_short djs ON bjt.job_title_short_id = djs.job_title_short_id
JOIN company_mart.dim_job_title djt ON bjt.job_title_id = djt.job_title_id
WHERE djs.job_title_short = 'Data Engineer'
LIMIT 10;

SELECT '=== Company Hiring Fact Sample ===' AS info;
SELECT 
    fchm.company_id,
    dc.company_name,
    djs.job_title_short,
    fchm.job_country,
    fchm.month_start_date,
    fchm.postings_count,
    fchm.median_salary_year
FROM company_mart.fact_company_hiring_monthly fchm
JOIN company_mart.dim_company dc ON fchm.company_id = dc.company_id
JOIN company_mart.dim_job_title_short djs ON fchm.job_title_short_id = djs.job_title_short_id
ORDER BY fchm.postings_count DESC, fchm.median_salary_year DESC 
LIMIT 10;





