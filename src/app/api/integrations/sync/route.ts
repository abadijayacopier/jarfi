import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';

const DEFAULT_NEON_REST_URL = 'https://ep-bold-base-a19sjdn2.apirest.ap-southeast-1.aws.neon.tech/neondb/rest/v1';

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

    const settings = await safeQuery(`SELECT \`key\`, \`value\` FROM Settings WHERE \`key\` NOT IN ('neon_db_url', 'neon_api_token')`);
    const activityLogs = await safeQuery(`SELECT id, action, description, color, created_at FROM ActivityLogs ORDER BY id DESC LIMIT 100`);

    return { users, routers, packages, odps, customers, invoices, tickets, settings, activityLogs };
}

// Mode A: Neon Data API (PostgREST v1) — e.g. https://ep-xxx.apirest.region.aws.neon.tech/neondb/rest/v1
async function neonRestUpsert(baseUrl: string, table: string, rows: any[], conflictKey: string, token?: string) {
    if (!rows || rows.length === 0) return 0;
    const cleanBase = baseUrl.replace(/\/+$/, '');
    const headers: Record<string, string> = {
        'Content-Type': 'application/json',
        'Prefer': 'resolution=merge-duplicates,return=minimal',
    };
    if (token && token.trim().length > 0) {
        headers['Authorization'] = `Bearer ${token.trim()}`;
    }

    const nowIso = new Date().toISOString();
    const payload = rows.map((row) => ({ ...row, synced_at: nowIso }));

    const res = await fetch(`${cleanBase}/${table}?on_conflict=${conflictKey}`, {
        method: 'POST',
        headers,
        body: JSON.stringify(payload),
    });

    if (!res.ok) {
        const text = await res.text();
        throw new Error(`Neon Data API (${table}) HTTP ${res.status}: ${text}`);
    }
    return payload.length;
}

// Mode B: Neon Serverless HTTP SQL — postgresql://user:pass@ep-xxx.neon.tech/neondb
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

export async function POST(req: Request) {
    try {
        const { target, neon_url, neon_api_token, sheets_webhook_url } = await req.json();

        let dbUrl = neon_url || process.env.NEON_DATABASE_URL || '';
        let apiToken = neon_api_token || process.env.NEON_API_TOKEN || '';

        if (!dbUrl) {
            try {
                const [s]: any = await pool.query("SELECT `key`, `value` FROM Settings WHERE `key` IN ('neon_db_url', 'neon_api_token')");
                for (const row of s) {
                    if (row.key === 'neon_db_url' && row.value) dbUrl = row.value;
                    if (row.key === 'neon_api_token' && row.value && !apiToken) apiToken = row.value;
                }
            } catch { /* ignore */ }
        }
        if (!dbUrl) dbUrl = DEFAULT_NEON_REST_URL;

        const isRestMode = dbUrl.startsWith('http://') || dbUrl.startsWith('https://');

        // Quick connection test for Neon
        if (target === 'neon_test') {
            if (isRestMode) {
                const cleanBase = dbUrl.replace(/\/+$/, '');
                const headers: Record<string, string> = { 'Accept': 'application/json' };
                if (apiToken) headers['Authorization'] = `Bearer ${apiToken}`;
                const res = await fetch(`${cleanBase}/jarfi_customers?limit=1`, { headers });
                if (!res.ok) {
                    const txt = await res.text();
                    return NextResponse.json({ error: `Neon Data API HTTP ${res.status}: ${txt}` }, { status: res.status });
                }
                return NextResponse.json({ success: true, mode: 'rest_v1', endpoint: cleanBase });
            } else {
                const ping = await neonSql(dbUrl, 'SELECT NOW() as server_time, current_database() as db_name');
                return NextResponse.json({ success: true, mode: 'sql_http', neon: ping.rows?.[0] || ping });
            }
        }

        const data = await fetchAllExportData();
        const results: Record<string, any> = {};

        // 1. Sync 9 tabel ke Neon PostgreSQL (REST v1 atau SQL HTTP)
        if (target === 'neon' || target === 'all') {
            if (isRestMode) {
                const counts = {
                    users: await neonRestUpsert(dbUrl, 'jarfi_users', data.users, 'id', apiToken),
                    routers: await neonRestUpsert(dbUrl, 'jarfi_routers', data.routers, 'id', apiToken),
                    packages: await neonRestUpsert(dbUrl, 'jarfi_packages', data.packages, 'id', apiToken),
                    odps: await neonRestUpsert(dbUrl, 'jarfi_odps', data.odps, 'id', apiToken),
                    customers: await neonRestUpsert(dbUrl, 'jarfi_customers', data.customers, 'id', apiToken),
                    invoices: await neonRestUpsert(dbUrl, 'jarfi_invoices', data.invoices, 'id', apiToken),
                    tickets: await neonRestUpsert(dbUrl, 'jarfi_tickets', data.tickets, 'id', apiToken),
                    settings: await neonRestUpsert(dbUrl, 'jarfi_settings', data.settings, 'key', apiToken),
                    activity_logs: await neonRestUpsert(dbUrl, 'jarfi_activity_logs', data.activityLogs, 'id', apiToken),
                };
                results.neon = { success: true, mode: 'rest_v1', tables: 9, counts };
            } else {
                for (const c of data.customers) {
                    await neonSql(
                        dbUrl,
                        `INSERT INTO jarfi_customers (id, name, phone, pppoe_username, connection_type, status, payment_status, package_name, price, router_name, odp_id, due_date, rx, tx, latitude, longitude, address, synced_at)
                         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,NOW())
                         ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, status=EXCLUDED.status, package_name=EXCLUDED.package_name, price=EXCLUDED.price, rx=EXCLUDED.rx, synced_at=NOW()`,
                        [c.id, c.name, c.phone || '', c.pppoe_username || '', c.connection_type, c.status || 'ACTIVE', c.payment_status, c.package_name, Number(c.price || 0), c.router_name, c.odp_id || null, Number(c.due_date || 10), Number(c.rx || -22.5), Number(c.tx || 2.1), c.latitude || '', c.longitude || '', c.address || '']
                    );
                }
                for (const inv of data.invoices) {
                    await neonSql(
                        dbUrl,
                        `INSERT INTO jarfi_invoices (id, customer_id, customer_name, pppoe_username, billing_month, amount, status, payment_method, cashier_name, paid_at, synced_at)
                         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,NOW())
                         ON CONFLICT (id) DO UPDATE SET amount=EXCLUDED.amount, status=EXCLUDED.status, paid_at=EXCLUDED.paid_at, synced_at=NOW()`,
                        [inv.id, inv.customer_id || null, inv.customer_name, inv.pppoe_username || '', inv.billing_month || '', Number(inv.amount || 0), inv.status || 'UNPAID', inv.payment_method || 'TUNAI', inv.cashier_name || '', inv.paid_at ? String(inv.paid_at) : '']
                    );
                }
                results.neon = {
                    success: true,
                    mode: 'sql_http',
                    counts: { customers: data.customers.length, invoices: data.invoices.length },
                };
            }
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
