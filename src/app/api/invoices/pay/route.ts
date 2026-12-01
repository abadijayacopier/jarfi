import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';
import { MikrotikService } from '@/lib/mikrotik';
import { sendTelegramNotification } from '@/lib/telegram';

export async function POST(req: Request) {
    try {
        const { invoice_id, customer_id, amount, billing_month, payment_method, cashier_name } = await req.json();

        let targetInvoiceId = invoice_id;
        let targetCustomerId = customer_id;

        if (!targetInvoiceId && !targetCustomerId) {
            return NextResponse.json({ error: 'invoice_id atau customer_id wajib diisi' }, { status: 400 });
        }

        const currentMonth = billing_month || new Date().toISOString().slice(0, 7);

        // Jika belum ada invoice_id, cari atau buat invoice bulan ini untuk customer tersebut
        if (!targetInvoiceId && targetCustomerId) {
            const [existing]: any = await pool.query(
                'SELECT id FROM Invoices WHERE customer_id = ? AND billing_month = ? LIMIT 1',
                [targetCustomerId, currentMonth]
            );
            if (existing.length > 0) {
                targetInvoiceId = existing[0].id;
            } else {
                const [custPkg]: any = await pool.query(
                    'SELECT p.price FROM Customers c LEFT JOIN Packages p ON c.package_id = p.id WHERE c.id = ?',
                    [targetCustomerId]
                );
                const billAmount = amount ?? custPkg[0]?.price ?? 0;
                const [ins]: any = await pool.query(
                    'INSERT INTO Invoices (customer_id, amount, status, billing_month, paid_at) VALUES (?, ?, ?, ?, CURRENT_TIMESTAMP)',
                    [targetCustomerId, billAmount, 'PAID', currentMonth]
                );
                targetInvoiceId = ins.insertId;
            }
        }

        // Tandai invoice sebagai PAID + simpan metode pembayaran & nama kasir
        try {
            await pool.query(
                'UPDATE Invoices SET status = ?, payment_method = ?, cashier_name = ?, paid_at = CURRENT_TIMESTAMP WHERE id = ?',
                ['PAID', payment_method || 'TUNAI', cashier_name || 'Kasir Mobile', targetInvoiceId]
            );
        } catch {
            await pool.query(
                'UPDATE Invoices SET status = ?, paid_at = CURRENT_TIMESTAMP WHERE id = ?',
                ['PAID', targetInvoiceId]
            );
        }

        // Ambil detail invoice + customer + router untuk auto-buka isolir jika perlu
        const [rows]: any = await pool.query(
            `SELECT i.*, c.id as cust_id, c.pppoe_username, c.status as customer_status,
                    COALESCE(u.name, c.pppoe_username) as customer_name, u.phone as customer_phone,
                    p.name as package_name,
                    r.ip_address, r.username as r_user, r.password as r_pass, r.api_port
             FROM Invoices i
             JOIN Customers c ON i.customer_id = c.id
             LEFT JOIN Users u ON c.user_id = u.id
             LEFT JOIN Packages p ON c.package_id = p.id
             LEFT JOIN Routers r ON c.router_id = r.id
             WHERE i.id = ?`,
            [targetInvoiceId]
        );

        if (rows.length === 0) {
            return NextResponse.json({ error: 'Invoice tidak ditemukan' }, { status: 404 });
        }

        const inv = rows[0];
        let reconnected = false;

        // Update payment_status di Customers
        try {
            await pool.query('UPDATE Customers SET payment_status = ? WHERE id = ?', ['paid', inv.cust_id]);
        } catch { /* column may not exist yet */ }

        // Jika pelanggan sedang ISOLATED, otomatis buka isolir di MikroTik!
        if (inv.customer_status === 'ISOLATED' && inv.ip_address && inv.pppoe_username) {
            try {
                const mk = new MikrotikService({
                    host: inv.ip_address,
                    user: inv.r_user,
                    password: inv.r_pass,
                    port: inv.api_port || 8728,
                });
                await mk.isolateUser(inv.pppoe_username, inv.package_name || 'default');
                await pool.query('UPDATE Customers SET status = ? WHERE id = ?', ['ACTIVE', inv.cust_id]);
                reconnected = true;
            } catch (mkErr: any) {
                console.error('Auto-reconnect MikroTik gagal:', mkErr.message);
            }
        }

        // Catat ke ActivityLogs dengan skema kolom asli (action, description, color)
        try {
            await pool.query(`
                CREATE TABLE IF NOT EXISTS ActivityLogs (
                    id INT AUTO_INCREMENT PRIMARY KEY,
                    action VARCHAR(255) NOT NULL,
                    description TEXT,
                    color VARCHAR(50) DEFAULT 'text-slate-400',
                    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            `);
            await pool.query(
                `INSERT INTO ActivityLogs (action, description, color) VALUES (?, ?, ?)`,
                [
                    `Pembayaran Kasir (${cashier_name || 'Mobile'})`,
                    `Invoice #${inv.id} - ${inv.customer_name} (${inv.pppoe_username}) Rp ${Number(inv.amount).toLocaleString('id-ID')} via ${payment_method || 'TUNAI'}${reconnected ? ' + Auto Buka Isolir' : ''}`,
                    'text-emerald-400',
                ]
            );
        } catch { /* ignore log error */ }

        // Kirim notifikasi Telegram (non-blocking)
        sendTelegramNotification(
            `💰 *PEMBAYARAN DITERIMA (KASIR)*\n\n👤 *Pelanggan:* ${inv.customer_name}\n💻 *PPPoE:* ${inv.pppoe_username}\n📅 *Periode:* ${inv.billing_month}\n💳 *Nominal:* Rp ${Number(inv.amount).toLocaleString('id-ID')}\n🏦 *Metode:* ${payment_method || 'TUNAI'}${reconnected ? '\n🟢 *Status:* Isolir otomatis dibuka' : ''}`
        ).catch(() => {});

        return NextResponse.json({
            success: true,
            reconnected,
            receipt: {
                invoice_id: inv.id,
                customer_name: inv.customer_name,
                customer_phone: inv.customer_phone || '-',
                pppoe_username: inv.pppoe_username,
                package_name: inv.package_name || 'Internet WiFi',
                billing_month: inv.billing_month,
                amount: Number(inv.amount),
                payment_method: payment_method || 'TUNAI',
                cashier_name: cashier_name || 'Admin Kasir',
                paid_at: new Date().toISOString(),
                reconnected,
            },
        });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}
