CREATE TABLE IF NOT EXISTS system_metrics (
    id SERIAL PRIMARY KEY,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    cpu_load_1m DOUBLE PRECISION NOT NULL,
    mem_used_pct DOUBLE PRECISION NOT NULL,
    disk_used_pct DOUBLE PRECISION NOT NULL
);

CREATE TABLE IF NOT EXISTS access_audit_logs (
    id SERIAL PRIMARY KEY,
    accessed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    client_ip VARCHAR(64) NOT NULL,
    forwarded_proto VARCHAR(16) NOT NULL,
    endpoint VARCHAR(128) NOT NULL,
    user_agent TEXT
);
