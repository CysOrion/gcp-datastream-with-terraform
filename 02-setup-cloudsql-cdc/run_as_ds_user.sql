DO $$
DECLARE
    slot_database name;
    slot_plugin name;
BEGIN
    IF current_database() <> 'appdb' THEN
        RAISE EXCEPTION 'Run this script in appdb';
    END IF;

    SELECT database, plugin INTO slot_database, slot_plugin
    FROM pg_replication_slots
    WHERE slot_name = 'demo';

    IF NOT FOUND THEN
        PERFORM pg_create_logical_replication_slot('demo', 'pgoutput');
    ELSIF slot_database IS DISTINCT FROM 'appdb'
       OR slot_plugin IS DISTINCT FROM 'pgoutput' THEN
        RAISE EXCEPTION 'Slot demo already exists with a different database or plugin';
    END IF;
END;
$$;
