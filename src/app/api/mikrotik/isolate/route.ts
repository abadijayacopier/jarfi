import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';
import { MikrotikService } from '@/lib/mikrotik';
import { sendTelegramNotification } from '@/lib/telegram';

export async function POST(req: Request) {
    try {
        const { customer_id, action } = await req.json();
        const mode = (action || 'isolate').toString().toLowerCase();

        const [customers]: any = await pool.query(`
            SELECT c.pppoe_username, c.status,
                   COALESCE(u.name, c.pppoe_username) as customer_name,
                   COALESCE(p.name, 'default') as package_name,
                   r.ip_address, r.username as mk_user, r.password as mk_pass, r.api_port, r.isolir_profile
            FROM Customers c
            LEFT JOIN Users u ON c.user_id = u.id
            LEFT JOIN Packages p ON c.package_id = p.id
            JOIN Routers r ON c.router_id = r.id
            WHERE c.id = ?
        `, [customer_id]);

        if (customers.length === 0) {
            return NextResponse.json({ error: 'Pelanggan atau Router tidak ditemukan' }, { status: 404 });
        }

        const data = customers[0];
        const mk = new MikrotikService({
            host: data.ip_address,
            user: data.mk_user,
            password: data.mk_pass,
            port: data.api_port || 8728,
        });

        if (mode === 'unisolate' || mode === 'activate') {
            await mk.isolateUser(data.pppoe_username, data.package_name || 'default');
            await pool.query('UPDATE Customers SET status = "ACTIVE" WHERE id = ?', [customer_id]);

            try {
                await pool.query(
                    'INSERT INTO ActivityLogs (action, description, color) VALUES (?, ?, ?)',
                    ['Buka Isolir PPPoE', `${data.customer_name} (${data.pppoe_username}) diaktifkan kembali ke profil ${data.package_name}.`, 'text-emerald-400']
                );
            } catch { /* ignore if table not ready */ }

            sendTelegramNotification(
                `🟢 *ISOLIR DIBUKA (MANUAL)*\n\n👤 *Nama:* ${data.customer_name}\n💻 *Username:* ${data.pppoe_username}\n📦 *Profil:* ${data.package_name}\n\nKoneksi pelanggan telah diaktifkan kembali.`
            ).catch(() => {});

            return NextResponse.json({ success: true, status: 'ACTIVE' });
        } else {
            const isolirProfile = data.isolir_profile || 'ISOLIR';
            await mk.isolateUser(data.pppoe_username, isolirProfile);
            await pool.query('UPDATE Customers SET status = "ISOLATED" WHERE id = ?', [customer_id]);

            try {
                await pool.query(
                    'INSERT INTO ActivityLogs (action, description, color) VALUES (?, ?, ?)',
                    ['Isolir Pelanggan', `${data.customer_name} (${data.pppoe_username}) diisolir ke profil ${isolirProfile}.`, 'text-rose-400']
                );
            } catch { /* ignore if table not ready */ }

            sendTelegramNotification(
                `⚠️ *PELANGGAN TERISOLIR (MANUAL)*\n\n👤 *Nama:* ${data.customer_name}\n💻 *Username:* ${data.pppoe_username}\n\nKoneksi pelanggan ini telah diisolir secara manual.`
            ).catch(() => {});

            return NextResponse.json({ success: true, status: 'ISOLATED' });
        }
    } catch (err: any) {
        return NextResponse.json({ error: err.message }, { status: 500 });
    }
}
