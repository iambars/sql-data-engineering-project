
-- =====================================================
-- STEP 1: CREATE DATA WAREHOUSE STRUCTURE
-- =====================================================

-- Full rebuild: remove existing schemas.
DROP SCHEMA IF EXISTS raw CASCADE;
DROP SCHEMA IF EXISTS staging CASCADE;
DROP SCHEMA IF EXISTS warehouse CASCADE;

-- Create schemas.
CREATE SCHEMA raw;
CREATE SCHEMA staging;
CREATE SCHEMA warehouse;


-- =====================================================
-- 1. COMPANY DIMENSION
-- =====================================================

CREATE TABLE warehouse.company_dim (
    company_id INTEGER PRIMARY KEY,
    name VARCHAR NOT NULL,
    link VARCHAR,
    link_google VARCHAR,
    thumbnail VARCHAR
);


-- =====================================================
-- 2. SKILLS DIMENSION
-- =====================================================

CREATE TABLE warehouse.skills_dim (
    skill_id INTEGER PRIMARY KEY,
    skills VARCHAR NOT NULL,
    type VARCHAR
);


-- =====================================================
-- 3. JOB POSTINGS FACT
-- =====================================================

CREATE TABLE warehouse.job_postings_fact (
    job_id INTEGER PRIMARY KEY,
    company_id INTEGER,

    job_title_short VARCHAR,
    job_title VARCHAR,

    job_location VARCHAR,
    job_via VARCHAR,
    job_schedule_type VARCHAR,

    job_work_from_home BOOLEAN,
    search_location VARCHAR,

    job_posted_date TIMESTAMP,

    job_no_degree_mention BOOLEAN,
    job_health_insurance BOOLEAN,

    job_country VARCHAR,

    salary_rate VARCHAR,
    salary_year_avg DOUBLE,
    salary_hour_avg DOUBLE,

    FOREIGN KEY (company_id)
        REFERENCES warehouse.company_dim(company_id)
);


-- =====================================================
-- 4. JOB SKILLS BRIDGE
-- =====================================================

CREATE TABLE warehouse.job_skills_bridge (
    skill_id INTEGER,
    job_id INTEGER,

    PRIMARY KEY (skill_id, job_id),
    FOREIGN KEY (skill_id)
        REFERENCES warehouse.skills_dim(skill_id),
    FOREIGN KEY (job_id)
        REFERENCES warehouse.job_postings_fact(job_id)
);


-- =====================================================
-- VERIFICATION
-- =====================================================

SHOW ALL TABLES;

SELECT
    'Warehouse structures created successfully'
    AS status;
