-- KopraGrade database roles and privileges (IT 108 - database security).
--
-- Run as the database owner (the same account that owns schema.sql), for example:
--   psql "postgresql://postgres:PASSWORD@localhost:5432/kopragrade_db" -f database/roles.sql
--
-- Two least-privilege roles are created:
--   kopragrade_app       -> the API account: SELECT/INSERT/UPDATE/DELETE on application tables
--   kopragrade_readonly  -> reporting account: SELECT only
--
-- No password is stored in this file. Give the application role a password once, outside
-- source control, then point DATABASE_URL at it:
--   ALTER ROLE kopragrade_app PASSWORD 'a-long-random-password';
--
-- The current app keeps connecting as its existing account; switching DATABASE_URL to
-- kopragrade_app is an optional hardening step documented in docs/database_security.md.

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'kopragrade_app') THEN
        CREATE ROLE kopragrade_app LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'kopragrade_readonly') THEN
        CREATE ROLE kopragrade_readonly NOLOGIN;
    END IF;
END
$$;

ALTER ROLE kopragrade_app NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
ALTER ROLE kopragrade_readonly NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
ALTER ROLE kopragrade_app SET search_path = kopragrade, public;

-- Database-level access: nothing for PUBLIC, connect only for the two roles.
DO $$
BEGIN
    EXECUTE format('REVOKE ALL ON DATABASE %I FROM PUBLIC', current_database());
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO kopragrade_app, kopragrade_readonly', current_database());
END
$$;

-- Schema-level access: PUBLIC cannot create objects, the roles can use the schema.
REVOKE ALL ON SCHEMA kopragrade FROM PUBLIC;
GRANT USAGE ON SCHEMA kopragrade TO kopragrade_app, kopragrade_readonly;

-- Application role: normal CRUD on tables and sequences, no DDL, no TRUNCATE.
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA kopragrade TO kopragrade_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA kopragrade TO kopragrade_app;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON ALL TABLES IN SCHEMA kopragrade FROM kopragrade_app;

-- Reporting role: SELECT only, including the views.
GRANT SELECT ON ALL TABLES IN SCHEMA kopragrade TO kopragrade_readonly;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
    ON ALL TABLES IN SCHEMA kopragrade FROM kopragrade_readonly;
REVOKE USAGE, UPDATE ON ALL SEQUENCES IN SCHEMA kopragrade FROM kopragrade_readonly;

-- Default privileges for objects created later by the owner.
ALTER DEFAULT PRIVILEGES IN SCHEMA kopragrade
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO kopragrade_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA kopragrade
    GRANT USAGE, SELECT ON SEQUENCES TO kopragrade_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA kopragrade
    GRANT SELECT ON TABLES TO kopragrade_readonly;
