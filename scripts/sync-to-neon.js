#!/usr/bin/env node
/**
 * JARFI NOC — CLI Sinkronisasi Database ke Neon PostgreSQL
 *
 * Cara pakai:
 *   1. Inisialisasi 9 tabel baru di Neon saja (tanpa MySQL lokal):
 *      NEON_DATABASE_URL="postgresql://user:pass@ep-xxx.neon.tech/neondb?sslmode=require" node scripts/sync-to-neon.js --init-only
 *
 *   2. Sinkronisasi penuh MySQL lokal -> Neon PostgreSQL:
 *      NEON_DATABASE_URL="postgresql://user:pass@ep-xxx.neon.tech/neondb?sslmode=require" node scripts/sync-to-neon.js
 */

const fs = require('fs');
const path = require('path');

const neonUrl = process.env.NEON_DATABASE_URL || process.argv.find((a) => a.startsWith('postgresql://') || a.startsWith('postgres://'));
const initOnly = process.argv.includes('--init-only');

if (!neonUrl) {
  console.error('❌ NEON_DATABASE_URL belum diberikan!');
  console.error('Contoh: NEON_DATABASE_URL="postgresql://user:pass@ep-xxx.neon.tech/neondb?sslmode=require" node scripts/sync-to-neon.js --init-only');
  process.exit(1);
}

async function neonSql(query, params = []) {
  const parsed = new URL(neonUrl);
  const endpoint = `https://${parsed.hostname}/sql`;
  const res = await fetch(endpoint, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Neon-Connection-String': neonUrl,
    },
    body: JSON.stringify({ query, params }),
  });
  if (!res.ok) {
    const txt = await res.text();
    throw new Error(`Neon HTTP ${res.status}: ${txt}`);
  }
  return res.json();
}

async function initSchema() {
  console.log('🔌 Menghubungkan ke Neon PostgreSQL...');
  const ping = await neonSql('SELECT current_database() AS db, NOW() AS now');
  console.log(`✅ Terhubung ke database Neon: ${ping.rows?.[0]?.db || 'ok'}`);

  const sqlPath = path.join(__dirname, '..', 'schema_neon.sql');
  const rawSql = fs.readFileSync(sqlPath, 'utf8');
  const statements = rawSql
    .split(';')
    .map((s) => s.replace(/--.*$/gm, '').trim())
    .filter((s) => s.length > 0);

  for (const stmt of statements) {
    await neonSql(stmt);
  }
  console.log(`✅ Berhasil membuat/memverifikasi ${statements.length} objek skema (9 tabel + index) di Neon!`);
}

async function syncFromMysql() {
  let mysql;
  try {
    mysql = require('mysql2/promise');
  } catch {
    console.log('ℹ️ mysql2 belum terinstal, jalankan `npm install` jika ingin migrasi data dari MySQL lokal.');
    return;
  }

  const conn = await mysql.createConnection({
    host: process.env.MYSQL_HOST || 'localhost',
    user: process.env.MYSQL_USER || 'root',
    password: process.env.MYSQL_PASSWORD || '',
    database: process.env.MYSQL_DATABASE || 'jarfi_db',
  });

  const safeSelect = async (sql) => {
    try {
      const [rows] = await conn.query(sql);
      return rows;
    } catch {
      return [];
    }
  };

  console.log('📦 Membaca data dari MySQL lokal...');
  const customers = await safeSelect(`
    SELECT c.id, COALESCE(u.name, c.pppoe_username) as name, u.phone,
           c.pppoe_username, COALESCE(c.connection_type, 'PPPOE') as connection_type,
           c.status, COALESCE(c.payment_status, 'unpaid') as payment_status,
           c.due_date, c.rx, c.tx, c.odp_id, c.latitude, c.longitude, c.address,
           COALESCE(p.name, '-') as package_name, COALESCE(p.price, 0) as price,
           COALESCE(r.name, '-') as router_name
    FROM Customers c
    LEFT JOIN Users u ON c.user_id = u.id
    LEFT JOIN Packages p ON c.package_id = p.id
    LEFT JOIN Routers r ON c.router_id = r.id
  `);
  const invoices = await safeSelect(`
    SELECT i.id, i.customer_id, COALESCE(u.name, c.pppoe_username) as customer_name,
           c.pppoe_username, i.billing_month, i.amount, i.status, i.paid_at
    FROM Invoices i
    LEFT JOIN Customers c ON i.customer_id = c.id
    LEFT JOIN Users u ON c.user_id = u.id
  `);
  const odps = await safeSelect('SELECT * FROM ODPs');
  const routers = await safeSelect('SELECT * FROM Routers');
  const packages = await safeSelect('SELECT * FROM Packages');

  for (const r of routers) {
    await neonSql(
      `INSERT INTO jarfi_routers (id, name, ip_address, api_port, username, isolir_profile, status, synced_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,NOW())
       ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, ip_address=EXCLUDED.ip_address, status=EXCLUDED.status, synced_at=NOW()`,
      [r.id, r.name, r.ip_address, Number(r.api_port || 8728), r.username || '', r.isolir_profile || 'ISOLIR', r.status || 'OFFLINE']
    );
  }
  for (const p of packages) {
    await neonSql(
      `INSERT INTO jarfi_packages (id, name, price, bandwidth_limit, synced_at)
       VALUES ($1,$2,$3,$4,NOW())
       ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, price=EXCLUDED.price, synced_at=NOW()`,
      [p.id, p.name, Number(p.price || 0), p.bandwidth_limit || '']
    );
  }
  for (const o of odps) {
    await neonSql(
      `INSERT INTO jarfi_odps (id, name, latitude, longitude, capacity, parent_id, synced_at)
       VALUES ($1,$2,$3,$4,$5,$6,NOW())
       ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, latitude=EXCLUDED.latitude, longitude=EXCLUDED.longitude, synced_at=NOW()`,
      [o.id, o.name, o.latitude || '', o.longitude || '', Number(o.capacity || 8), o.parent_id || null]
    );
  }
  for (const c of customers) {
    await neonSql(
      `INSERT INTO jarfi_customers (id, name, phone, pppoe_username, connection_type, status, payment_status, package_name, price, router_name, odp_id, due_date, rx, tx, latitude, longitude, address, synced_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,NOW())
       ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, status=EXCLUDED.status, package_name=EXCLUDED.package_name, price=EXCLUDED.price, rx=EXCLUDED.rx, synced_at=NOW()`,
      [c.id, c.name, c.phone || '', c.pppoe_username || '', c.connection_type, c.status || 'ACTIVE', c.payment_status, c.package_name, Number(c.price || 0), c.router_name, c.odp_id || null, Number(c.due_date || 10), Number(c.rx || -22.5), Number(c.tx || 2.1), c.latitude || '', c.longitude || '', c.address || '']
    );
  }
  for (const inv of invoices) {
    await neonSql(
      `INSERT INTO jarfi_invoices (id, customer_id, customer_name, pppoe_username, billing_month, amount, status, paid_at, synced_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,NOW())
       ON CONFLICT (id) DO UPDATE SET amount=EXCLUDED.amount, status=EXCLUDED.status, paid_at=EXCLUDED.paid_at, synced_at=NOW()`,
      [inv.id, inv.customer_id || null, inv.customer_name, inv.pppoe_username || '', inv.billing_month || '', Number(inv.amount || 0), inv.status || 'UNPAID', inv.paid_at ? String(inv.paid_at) : '']
    );
  }

  await conn.end();
  console.log(`🎉 Sinkronisasi selesai! Routers: ${routers.length}, Paket: ${packages.length}, ODP: ${odps.length}, Pelanggan: ${customers.length}, Tagihan: ${invoices.length}`);
}

(async () => {
  try {
    await initSchema();
    if (!initOnly) {
      await syncFromMysql();
    }
  } catch (err) {
    console.error('❌ Gagal sinkronisasi ke Neon:', err.message);
    process.exit(1);
  }
})();
