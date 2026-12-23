#!/usr/bin/env bash
# Applies every migration to an empty Postgres database with stand-ins for Supabase's auth schema and
# roles, then runs the SQL tests in this folder. CI runs it against a Postgres service; locally:
#   PGHOST=localhost PGUSER=postgres db/tests/run.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
db="${PGDATABASE_TEST:-study_coach_test}"
psql_admin=(psql -v ON_ERROR_STOP=1 -q -d postgres)
"${psql_admin[@]}" -c "drop database if exists $db" -c "create database $db"
for role in anon authenticated service_role; do
  "${psql_admin[@]}" -c "do \$\$ begin create role $role nologin; exception when duplicate_object then null; end \$\$"
done
psql_db=(psql -v ON_ERROR_STOP=1 -q -d "$db")
"${psql_db[@]}" -f "$here/supabase_stub.sql"
for migration in "$here"/../migrations/*.sql; do
  echo "migration $(basename "$migration")"
  "${psql_db[@]}" -f "$migration" > /dev/null
done
for test in "$here"/*_test.sql; do
  echo "test $(basename "$test")"
  "${psql_db[@]}" -f "$test"
done
echo "all database tests passed"
