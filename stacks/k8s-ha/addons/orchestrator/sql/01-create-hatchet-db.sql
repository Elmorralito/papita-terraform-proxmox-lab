-- Provision dedicated Hatchet metadata DB on misc-core (172.16.20.10).
-- Run as postgres superuser AFTER pg18-smoke.sh succeeds.
-- Replace CHANGE_ME before apply. Do not share credentials with the piggies OLTP role.
--
-- Also verify: SHOW max_connections;  -- target >= 200 on misc-core
--               ALTER SYSTEM SET max_connections = 200;  -- requires restart if changed

CREATE ROLE hatchet LOGIN PASSWORD 'CHANGE_ME';
CREATE DATABASE hatchet OWNER hatchet;
ALTER DATABASE hatchet SET timezone TO 'UTC';

-- Optional: confirm UTC enforcement expected by Hatchet (DATABASE_ENFORCE_UTC_TIMEZONE).
-- \c hatchet
-- SHOW timezone;
