-- =====================================
-- Run this script as appuser
-- =====================================

-- =====================================
-- Configure the datastream user created by Terraform
-- =====================================
DO $$
DECLARE
    can_log_in_and_replicate boolean;
BEGIN
    SELECT rolcanlogin AND rolreplication
    INTO can_log_in_and_replicate
    FROM pg_roles
    WHERE rolname = 'datastream';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'The datastream user is missing. Apply 01-setup-cloudsql first.';
    ELSIF NOT can_log_in_and_replicate THEN
        ALTER ROLE datastream WITH LOGIN REPLICATION;
    END IF;
END;
$$;
GRANT CONNECT ON DATABASE appdb TO datastream;
GRANT USAGE ON SCHEMA public TO datastream;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO datastream;
-- Default privileges apply to future tables created by the setup role.
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO datastream;

-- =====================================
-- Create publication
-- =====================================
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_publication WHERE pubname = 'demo_publication') THEN
        CREATE PUBLICATION demo_publication FOR TABLES IN SCHEMA public;
    END IF;
END;
$$;

-- =====================================
-- Create table
-- =====================================
CREATE TABLE IF NOT EXISTS public.account_balance (
    account_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    balance numeric(12, 2) NOT NULL,
    last_updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

ALTER TABLE public.account_balance REPLICA IDENTITY DEFAULT;

GRANT SELECT ON public.account_balance TO datastream;

-- Insert mock data
DO $$
BEGIN
    FOR row_number IN 1..30 LOOP
        INSERT INTO public.account_balance (balance)
        VALUES (round((random() * 10000)::numeric, 2));
    END LOOP;
END;
$$;
