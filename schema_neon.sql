-- ============================================================
-- JARFI NOC — Neon PostgreSQL Schema (Full Android + Web Sync)
-- Jalankan langsung di Neon SQL Editor atau otomatis via:
--   POST /api/integrations/sync { "target": "neon" }
--   atau: node scripts/sync-to-neon.js --init-only
-- ============================================================

CREATE TABLE IF NOT EXISTS jarfi_users (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT UNIQUE NOT NULL,
  role TEXT DEFAULT 'TEKNISI',
  phone TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_routers (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  ip_address TEXT NOT NULL,
  api_port INTEGER DEFAULT 8728,
  username TEXT,
  isolir_profile TEXT DEFAULT 'ISOLIR',
  status TEXT DEFAULT 'OFFLINE',
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_packages (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  price NUMERIC(12,2) DEFAULT 0,
  bandwidth_limit TEXT,
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_odps (
  id INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  latitude TEXT,
  longitude TEXT,
  capacity INTEGER DEFAULT 8,
  used_ports INTEGER DEFAULT 0,
  parent_id INTEGER,
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_customers (
  id INTEGER PRIMARY KEY,
  name TEXT,
  phone TEXT,
  pppoe_username TEXT,
  connection_type TEXT DEFAULT 'PPPOE',
  status TEXT DEFAULT 'ACTIVE',
  payment_status TEXT DEFAULT 'unpaid',
  package_name TEXT,
  price NUMERIC(12,2) DEFAULT 0,
  router_name TEXT,
  odp_id INTEGER,
  due_date INTEGER DEFAULT 10,
  rx DOUBLE PRECISION DEFAULT -22.5,
  tx DOUBLE PRECISION DEFAULT 2.1,
  latitude TEXT,
  longitude TEXT,
  address TEXT,
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_invoices (
  id INTEGER PRIMARY KEY,
  customer_id INTEGER,
  customer_name TEXT,
  pppoe_username TEXT,
  billing_month TEXT,
  amount NUMERIC(12,2) DEFAULT 0,
  status TEXT DEFAULT 'UNPAID',
  payment_method TEXT DEFAULT 'TUNAI',
  cashier_name TEXT,
  paid_at TEXT,
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_tickets (
  id INTEGER PRIMARY KEY,
  customer_id INTEGER,
  customer_name TEXT,
  customer_phone TEXT,
  subject TEXT NOT NULL,
  description TEXT,
  technician_notes TEXT,
  priority TEXT DEFAULT 'MEDIUM',
  status TEXT DEFAULT 'OPEN',
  created_at TEXT,
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_settings (
  key TEXT PRIMARY KEY,
  value TEXT,
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS jarfi_activity_logs (
  id INTEGER PRIMARY KEY,
  action TEXT NOT NULL,
  description TEXT,
  color TEXT,
  created_at TEXT,
  synced_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_jarfi_customers_pppoe ON jarfi_customers(pppoe_username);
CREATE INDEX IF NOT EXISTS idx_jarfi_invoices_month ON jarfi_invoices(billing_month);
CREATE INDEX IF NOT EXISTS idx_jarfi_tickets_status ON jarfi_tickets(status);
