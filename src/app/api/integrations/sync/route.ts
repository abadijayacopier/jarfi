import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';

async function safeQuery(sql: string) {
    try {
        const [rows]: any = await pool.query(sql);
        return rows;
    } catch {
        return [];
    }
}

async function fetchAllExportData() {
    const users = await safeQuery(`SELECT id, name, email, role, phone, created_at FROM Users ORDER BY id DESC`);
    const routers = await safeQuery(`SELECT id, name, ip_address, api_port, username, COALESCE(isolir_profile, 'ISOLIR') as isolir_profile, status FROM Routers ORDER BY id DESC`);
    const packages = await safeQuery(`SELECT id, name, price, bandwidth_limit FROM Packages ORDER BY id DESC`);

    const customers = await safeQuery(`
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
        ORDER BY c.id DESC
    `);

    const invoices = await safeQuery(`
        SELECT i.id, i.customer_id, COALESCE(u.name, c.pppoe_username) as customer_name,
               c.pppoe_username, i.billing_month, i.amount, i.status,
               COALESCE(i.payment_method, 'TUNAI') as payment_method,
               i.cashier_name, i.paid_at
        FROM Invoices i
        LEFT JOIN Customers c ON i.customer_id = c.id
        LEFT JOIN Users u ON c.user_id = u.id
        ORDER BY i.id DESC
    `);

    const tickets = await safeQuery(`
        SELECT t.id, t.customer_id, COALESCE(u.name, c.pppoe_username, 'Umum') as customer_name,
               u.phone as customer_phone, t.subject, t.description, t.technician_notes,
               t.priority, t.status, t.created_at
        FROM SupportTickets t
        LEFT JOIN Customers c ON t.customer_id = c.id
        LEFT JOIN Users u ON c.user_id = u.id
        ORDER BY t.id DESC
    `);

    const odps = await safeQuery(`
        SELECT o.id, o.name, o.latitude, o.longitude, o.capacity, o.parent_id,
               (SELECT COUNT(*) FROM Customers WHERE odp_id = o.id) as used_ports
        FROM ODPs o
    `);

    const settings = await safeQuery(`SELECT \`key\`, \`value\` FROM Settings WHERE \`key\` NOT IN ('neon_db_url')`);
    const activityLogs = await safeQuery(`SELECT id, action, description, color, created_at FROM ActivityLogs ORDER BY id DESC LIMIT 100`);

    return { users, routers, packages, odps, customers, invoices, tickets, settings, activityLogs };
}

// Neon Serverless HTTP SQL helper (zero extra npm dependencies required)
async function neonSql(connectionString: string, query: string, params: any[] = []) {
    const parsed = new URL(connectionString);
    const endpoint = `https://${parsed.hostname}/sql`;
    const res = await fetch(endpoint, {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
            'Neon-Connection-String': connectionString,
        },
        body: JSON.stringify({ query, params }),
    });
    if (!res.ok) {
        const text = await res.text();
        throw new Error(`Neon SQL Error (${res.status}): ${text}`);
    }
    return res.json();
}

async function ensureNeonTables(dbUrl: string) {
    const ddls = [
        `CREATE TABLE IF NOT EXISTS jarfi_users (
            id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT UNIQUE NOT NULL,
            role TEXT DEFAULT 'TEKNISI', phone TEXT, created_at TEXT, synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_routers (
            id INTEGER PRIMARY KEY, name TEXT NOT NULL, ip_address TEXT NOT NULL,
            api_port INTEGER DEFAULT 8728, username TEXT, isolir_profile TEXT DEFAULT 'ISOLIR',
            status TEXT DEFAULT 'OFFLINE', synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_packages (
            id INTEGER PRIMARY KEY, name TEXT NOT NULL, price NUMERIC(12,2) DEFAULT 0,
            bandwidth_limit TEXT, synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_odps (
            id INTEGER PRIMARY KEY, name TEXT NOT NULL, latitude TEXT, longitude TEXT,
            capacity INTEGER DEFAULT 8, used_ports INTEGER DEFAULT 0, parent_id INTEGER,
            synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_customers (
            id INTEGER PRIMARY KEY, name TEXT, phone TEXT, pppoe_username TEXT,
            connection_type TEXT DEFAULT 'PPPOE', status TEXT DEFAULT 'ACTIVE',
            payment_status TEXT DEFAULT 'unpaid', package_name TEXT, price NUMERIC(12,2) DEFAULT 0,
            router_name TEXT, odp_id INTEGER, due_date INTEGER DEFAULT 10,
            rx DOUBLE PRECISION DEFAULT -22.5, tx DOUBLE PRECISION DEFAULT 2.1,
            latitude TEXT, longitude TEXT, address TEXT, synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_invoices (
            id INTEGER PRIMARY KEY, customer_id INTEGER, customer_name TEXT, pppoe_username TEXT,
            billing_month TEXT, amount NUMERIC(12,2) DEFAULT 0, status TEXT DEFAULT 'UNPAID',
            payment_method TEXT DEFAULT 'TUNAI', cashier_name TEXT, paid_at TEXT,
            synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_tickets (
            id INTEGER PRIMARY KEY, customer_id INTEGER, customer_name TEXT, customer_phone TEXT,
            subject TEXT NOT NULL, description TEXT, technician_notes TEXT,
            priority TEXT DEFAULT 'MEDIUM', status TEXT DEFAULT 'OPEN', created_at TEXT,
            synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_settings (
            key TEXT PRIMARY KEY, value TEXT, synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
        `CREATE TABLE IF NOT EXISTS jarfi_activity_logs (
            id INTEGER PRIMARY KEY, action TEXT NOT NULL, description TEXT, color TEXT,
            created_at TEXT, synced_at TIMESTAMPTZ DEFAULT NOW()
        )`,
    ];

    for (const ddl of ddls) {
        await neonSql(dbUrl, ddl);
    }
}

export async function POST(req: Request) {
    try {
        const { target, neon_url, sheets_webhook_url } = await req.json();

        // Quick connection test for Neon
        if (target === 'neon_test') {
            let dbUrl = neon_url || process.env.NEON_DATABASE_URL;
            if (!dbUrl) {
                const [s]: any = await pool.query("SELECT `value` FROM Settings WHERE `key` = 'neon_db_url'");
                dbUrl = s[0]?.value;
            }
            if (!dbUrl) {
                return NextResponse.json({ error: 'Neon Database URL belum diisi' }, { status: 400 });
            }
            const ping = await neonSql(dbUrl, 'SELECT NOW() as server_time, current_database() as db_name');
            return NextResponse.json({ success: true, neon: ping.rows?.[0] || ping });
        }

        const data = await fetchAllExportData();
        const results: Record<string, any> = {};

        // 1. Sync 9 tabel ke Neon PostgreSQL (Auto-create tables + Upsert)
        if (target === 'neon' || target === 'all') {
            let dbUrl = neon_url || process.env.NEON_DATABASE_URL;
            if (!dbUrl) {
                const [s]: any = await pool.query("SELECT `value` FROM Settings WHERE `key` = 'neon_db_url'");
                dbUrl = s[0]?.value;
            }
            if (!dbUrl) {
                return NextResponse.json({ error: 'Neon Database URL belum dikonfigurasi' }, { status: 400 });
            }

            await ensureNeonTables(dbUrl);

            for (const u of data.users) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_users (id, name, email, role, phone, created_at, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,NOW())
                     ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, role=EXCLUDED.role, phone=EXCLUDED.phone, synced_at=NOW()`,
                    [u.id, u.name, u.email, u.role || 'TEKNISI', u.phone || '', u.created_at ? String(u.created_at) : '']
                );
            }

            for (const r of data.routers) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_routers (id, name, ip_address, api_port, username, isolir_profile, status, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,$7,NOW())
                     ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, ip_address=EXCLUDED.ip_address, status=EXCLUDED.status, synced_at=NOW()`,
                    [r.id, r.name, r.ip_address, Number(r.api_port || 8728), r.username || '', r.isolir_profile || 'ISOLIR', r.status || 'OFFLINE']
                );
            }

            for (const p of data.packages) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_packages (id, name, price, bandwidth_limit, synced_at)
                     VALUES ($1,$2,$3,$4,NOW())
                     ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, price=EXCLUDED.price, bandwidth_limit=EXCLUDED.bandwidth_limit, synced_at=NOW()`,
                    [p.id, p.name, Number(p.price || 0), p.bandwidth_limit || '']
                );
            }

            for (const o of data.odps) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_odps (id, name, latitude, longitude, capacity, used_ports, parent_id, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,$7,NOW())
                     ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, latitude=EXCLUDED.latitude, longitude=EXCLUDED.longitude, capacity=EXCLUDED.capacity, used_ports=EXCLUDED.used_ports, synced_at=NOW()`,
                    [o.id, o.name, o.latitude || '', o.longitude || '', Number(o.capacity || 8), Number(o.used_ports || 0), o.parent_id || null]
                );
            }

            for (const c of data.customers) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_customers (id, name, phone, pppoe_username, connection_type, status, payment_status, package_name, price, router_name, odp_id, due_date, rx, tx, latitude, longitude, address, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,NOW())
                     ON CONFLICT (id) DO UPDATE SET
                       name=EXCLUDED.name, phone=EXCLUDED.phone, status=EXCLUDED.status, payment_status=EXCLUDED.payment_status,
                       package_name=EXCLUDED.package_name, price=EXCLUDED.price, rx=EXCLUDED.rx, latitude=EXCLUDED.latitude, longitude=EXCLUDED.longitude, synced_at=NOW()`,
                    [c.id, c.name, c.phone || '', c.pppoe_username || '', c.connection_type, c.status || 'ACTIVE', c.payment_status, c.package_name, Number(c.price || 0), c.router_name, c.odp_id || null, Number(c.due_date || 10), Number(c.rx || -22.5), Number(c.tx || 2.1), c.latitude || '', c.longitude || '', c.address || '']
                );
            }

            for (const inv of data.invoices) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_invoices (id, customer_id, customer_name, pppoe_username, billing_month, amount, status, payment_method, cashier_name, paid_at, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,NOW())
                     ON CONFLICT (id) DO UPDATE SET
                       amount=EXCLUDED.amount, status=EXCLUDED.status, payment_method=EXCLUDED.payment_method, cashier_name=EXCLUDED.cashier_name, paid_at=EXCLUDED.paid_at, synced_at=NOW()`,
                    [inv.id, inv.customer_id || null, inv.customer_name, inv.pppoe_username || '', inv.billing_month || '', Number(inv.amount || 0), inv.status || 'UNPAID', inv.payment_method || 'TUNAI', inv.cashier_name || '', inv.paid_at ? String(inv.paid_at) : '']
                );
            }

            for (const t of data.tickets) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_tickets (id, customer_id, customer_name, customer_phone, subject, description, technician_notes, priority, status, created_at, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,NOW())
                     ON CONFLICT (id) DO UPDATE SET
                       status=EXCLUDED.status, priority=EXCLUDED.priority, technician_notes=EXCLUDED.technician_notes, synced_at=NOW()`,
                    [t.id, t.customer_id || null, t.customer_name, t.customer_phone || '', t.subject, t.description || '', t.technician_notes || '', t.priority || 'MEDIUM', t.status || 'OPEN', t.created_at ? String(t.created_at) : '']
                );
            }

            for (const s of data.settings) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_settings (key, value, synced_at) VALUES ($1,$2,NOW())
                     ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value, synced_at=NOW()`,
                    [s.key, s.value || '']
                );
            }

            for (const l of data.activityLogs) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_activity_logs (id, action, description, color, created_at, synced_at)
                     VALUES ($1,$2,$3,$4,$5,NOW())
                     ON CONFLICT (id) DO NOTHING`,
                    [l.id, l.action, l.description || '', l.color || '', l.created_at ? String(l.created_at) : '']
                );
            }

            results.neon = {
                success: true,
                tables: 9,
                counts: {
                    users: data.users.length,
                    routers: data.routers.length,
                    packages: data.packages.length,
                    odps: data.odps.length,
                    customers: data.customers.length,
                    invoices: data.invoices.length,
                    tickets: data.tickets.length,
                    settings: data.settings.length,
                    activity_logs: data.activityLogs.length,
                },
            };
        }

        // 2. Sync ke Google Spreadsheet (Auto-create sheet tabs via Apps Script Web App)
        if (target === 'sheets' || target === 'all') {
            let webhookUrl = sheets_webhook_url || process.env.SHEETS_WEBHOOK_URL;
            if (!webhookUrl) {
                const [s]: any = await pool.query("SELECT `value` FROM Settings WHERE `key` = 'sheets_webhook_url'");
                webhookUrl = s[0]?.value;
            }
            if (!webhookUrl) {
                return NextResponse.json({ error: 'URL Google Apps Script Spreadsheet belum dikonfigurasi' }, { status: 400 });
            }

            const sheetRes = await fetch(webhookUrl, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    action: 'sync_all',
                    auto_create_sheets: true,
                    timestamp: new Date().toISOString(),
                    sheets: {
                        Pelanggan: data.customers,
                        Tagihan: data.invoices,
                        Gangguan: data.tickets,
                        ODP: data.odps,
                        Router: data.routers,
                        Paket: data.packages,
                    },
                }),
            });

            if (!sheetRes.ok) {
                const errText = await sheetRes.text();
                throw new Error(`Google Sheets Sync Error (${sheetRes.status}): ${errText}`);
            }

            results.sheets = {
                success: true,
                sheets_created_or_updated: ['Pelanggan', 'Tagihan', 'Gangguan', 'ODP', 'Router', 'Paket'],
                counts: {
                    customers: data.customers.length,
                    invoices: data.invoices.length,
                    tickets: data.tickets.length,
                    odps: data.odps.length,
                },
            };
        }

        return NextResponse.json({
            success: true,
            message: 'Sinkronisasi Cloud berhasil',
            results,
        });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}
