
-- =====================================================
-- JOB MARKET ANALYTICS
-- DATA WAREHOUSE AND DATA MARTS
-- =====================================================

-- Execution:
-- duckdb job_market.duckdb -c ".read 00_build_pipeline.sql"

.timer on

-- =====================================================
-- STEP 1: DATA WAREHOUSE
-- =====================================================

.read warehouse/01_create_warehouse.sql
.read warehouse/02_load_warehouse.sql

-- =====================================================
-- STEP 2: DATA MARTS
-- =====================================================

.read marts/03_create_flat_mart.sql
.read marts/04_create_skills_mart.sql
.read marts/05_create_priority_mart.sql
.read marts/06_update_priority_mart.sql
.read marts/07_create_company_mart.sql

-- =====================================================
-- STEP 3: DATA VALIDATION
-- =====================================================

.read validation/validate_pipeline.sql

-- =====================================================
-- COMPLETION
-- =====================================================

SELECT
    'JOB MARKET ANALYTICS PIPELINE COMPLETED'
    AS pipeline_status;

SELECT
    CURRENT_TIMESTAMP AS execution_completed_at;
