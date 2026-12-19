#!/usr/bin/env bash
# ============================================================================
# Legal to Fly — Full End-to-End Database Reproduction Pipeline
# Prepared by Mostafa Makkawy Mohamed (ID: 931250616)
# Role: Problems Log, Documentation Integration & Defense Readiness Lead
#
# Runs every deliverable from scratch, in order, against one database:
#   1. 01_schema.sql               (DDL: 17 tables, constraints, triggers)
#   2. 02_seed_data.sql            (seed + engineered boundary cases)
#   3. 03_queries.sql              (3 mandatory + 6 extended compliance queries)
#   4. ddl_verification_tests.sql  (T01–T24 rolled-back DDL/trigger suite)
#   5. edge_case_tests.sql         (boundary + negative tests, rolled back)
#
# Usage (from the airline-roster-db/ folder):
#   bash tests/run_full_pipeline.sh [database_name]
# Requires PostgreSQL 15+ and psql on PATH. Default database: airline_roster_db.
# ============================================================================
set -euo pipefail

DB="${1:-airline_roster_db}"
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

run_sql() {
    echo "==> $1"
    psql -v ON_ERROR_STOP=1 -U postgres -d "$DB" -f "$BASE_DIR/$1"
}

run_sql "sql/01_schema.sql"
run_sql "sql/02_seed_data.sql"
run_sql "sql/03_queries.sql"
run_sql "tests/ddl_verification_tests.sql"
run_sql "tests/edge_case_tests.sql"

echo "==> Pipeline finished: schema, seed, queries, DDL tests, edge-case tests."
