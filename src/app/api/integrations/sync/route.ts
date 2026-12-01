import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';

async function fetchAllExportData() {
    const [customers]: any = await pool.query(`
        SELECT c.id, COALESCE(u.name, c.pppoe_username) as name, u.phone,
               c.pppoe_username, c.status, c.due_date, c.rx, c.latitude, c.longitude,
               COALESCE(p.name, '-') as package_name, COALESCE(p.price, 0) as price,
               COALESCE(r.name, '-') as router_name
        FROM Customers c
        LEFT JOIN Users u ON c.user_id = u.id
        LEFT JOIN Packages p ON c.package_id = p.id
        LEFT JOIN Routers r ON c.router_id = r.id
        ORDER BY c.id DESC
    `);

    const [invoices]: any = await pool.query(`
        SELECT i.id, COALESCE(u.name, c.pppoe_username) as customer_name,
               c.pppoe_username, i.billing_month, i.amount, i.status, i.paid_at
        FROM Invoices i
        LEFT JOIN Customers c ON i.customer_id = c.id
        LEFT JOIN Users u ON c.user_id = u.id
        ORDER BY i.id DESC
    `);

    let tickets: any[] = [];
    try {
        const [tRows]: any = await pool.query(`
            SELECT t.id, COALESCE(u.name, c.pppoe_username, 'Umum') as customer_name,
                   t.subject, t.description, t.priority, t.status, t.created_at
            FROM SupportTickets t
            LEFT JOIN Customers c ON t.customer_id = c.id
            LEFT JOIN Users u ON c.user_id = u.id
            ORDER BY t.id DESC
        `);
        tickets = tRows;
    } catch { /* table may not exist yet */ }

    let odps: any[] = [];
    try {
        const [oRows]: any = await pool.query(`
            SELECT o.id, o.name, o.latitude, o.longitude, o.capacity,
                   (SELECT COUNT(*) FROM Customers WHERE odp_id = o.id) as used_ports
            FROM ODPs o
        `);
        odps = oRows;
    } catch { /* table may not exist yet */ }

    return { customers, invoices, tickets, odps };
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

export async function POST(req: Request) {
    try {
        const { target, neon_url, sheets_webhook_url } = await req.json();
        const data = await fetchAllExportData();
        const results: Record<string, any> = {};

        // 1. Sync ke Neon PostgreSQL (Auto-create tables + Upsert)
        if (target === 'neon' || target === 'all') {
            let dbUrl = neon_url;
            if (!dbUrl) {
                const [s]: any = await pool.query("SELECT `value` FROM Settings WHERE `key` = 'neon_db_url'");
                dbUrl = s[0]?.value;
            }
            if (!dbUrl) {
                return NextResponse.json({ error: 'Neon Database URL belum dikonfigurasi' }, { status: 400 });
            }

            // Auto-create tables on Neon PostgreSQL
            await neonSql(dbUrl, `
                CREATE TABLE IF NOT EXISTS jarfi_customers (
                    id INTEGER PRIMARY KEY,
                    name TEXT,
                    phone TEXT,
                    pppoe_username TEXT,
                    status TEXT,
                    package_name TEXT,
                    price NUMERIC,
                    router_name TEXT,
                    due_date INTEGER,
                    rx DOUBLE PRECISION,
                    synced_at TIMESTAMPTZ DEFAULT NOW()
                )
            `);
            await neonSql(dbUrl, `
                CREATE TABLE IF NOT EXISTS jarfi_invoices (
                    id INTEGER PRIMARY KEY,
                    customer_name TEXT,
                    pppoe_username TEXT,
                    billing_month TEXT,
                    amount NUMERIC,
                    status TEXT,
                    paid_at TEXT,
                    synced_at TIMESTAMPTZ DEFAULT NOW()
                )
            `);
            await neonSql(dbUrl, `
                CREATE TABLE IF NOT EXISTS jarfi_tickets (
                    id INTEGER PRIMARY KEY,
                    customer_name TEXT,
                    subject TEXT,
                    priority TEXT,
                    status TEXT,
                    created_at TEXT,
                    synced_at TIMESTAMPTZ DEFAULT NOW()
                )
            `);

            for (const c of data.customers) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_customers (id, name, phone, pppoe_username, status, package_name, price, router_name, due_date, rx, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,NOW())
                     ON CONFLICT (id) DO UPDATE SET
                       name=EXCLUDED.name, phone=EXCLUDED.phone, status=EXCLUDED.status,
                       package_name=EXCLUDED.package_name, price=EXCLUDED.price, rx=EXCLUDED.rx, synced_at=NOW()`,
                    [c.id, c.name, c.phone || '', c.pppoe_username || '', c.status || 'ACTIVE', c.package_name, Number(c.price || 0), c.router_name, c.due_date || 1, Number(c.rx || 0)]
                );
            }

            for (const inv of data.invoices) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_invoices (id, customer_name, pppoe_username, billing_month, amount, status, paid_at, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,$7,NOW())
                     ON CONFLICT (id) DO UPDATE SET
                       amount=EXCLUDED.amount, status=EXCLUDED.status, paid_at=EXCLUDED.paid_at, synced_at=NOW()`,
                    [inv.id, inv.customer_name, inv.pppoe_username || '', inv.billing_month || '', Number(inv.amount || 0), inv.status || 'UNPAID', inv.paid_at ? String(inv.paid_at) : '']
                );
            }

            for (const t of data.tickets) {
                await neonSql(
                    dbUrl,
                    `INSERT INTO jarfi_tickets (id, customer_name, subject, priority, status, created_at, synced_at)
                     VALUES ($1,$2,$3,$4,$5,$6,NOW())
                     ON CONFLICT (id) DO UPDATE SET
                       status=EXCLUDED.status, priority=EXCLUDED.priority, synced_at=NOW()`,
                    [t.id, t.customer_name, t.subject, t.priority, t.status, t.created_at ? String(t.created_at) : '']
                );
            }

            results.neon = {
                success: true,
                customers: data.customers.length,
                invoices: data.invoices.length,
                tickets: data.tickets.length,
            };
        }

        // 2. Sync ke Google Spreadsheet (Auto-create sheet tabs via Apps Script Web App)
        if (target === 'sheets' || target === 'all') {
            let webhookUrl = sheets_webhook_url;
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
                    },
                }),
            });

            if (!sheetRes.ok) {
                const errText = await sheetRes.text();
                throw new Error(`Google Sheets Sync Error (${sheetRes.status}): ${errText}`);
            }

            results.sheets = {
                success: true,
                sheets_created_or_updated: ['Pelanggan', 'Tagihan', 'Gangguan', 'ODP'],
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
