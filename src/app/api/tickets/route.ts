import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';

async function ensureSchema() {
    const tableQuery = `
        CREATE TABLE IF NOT EXISTS SupportTickets (
            id INT AUTO_INCREMENT PRIMARY KEY,
            customer_id INT,
            subject VARCHAR(255) NOT NULL,
            description TEXT,
            technician_notes TEXT,
            status ENUM('OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED') DEFAULT 'OPEN',
            priority ENUM('LOW', 'MEDIUM', 'HIGH', 'CRITICAL') DEFAULT 'MEDIUM',
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            FOREIGN KEY (customer_id) REFERENCES Customers(id) ON DELETE SET NULL
        )
    `;
    await pool.query(tableQuery);
    try {
        await pool.query('ALTER TABLE SupportTickets ADD COLUMN technician_notes TEXT');
    } catch { /* column likely exists */ }
}

export async function GET() {
    try {
        await ensureSchema();
        const [rows]: any = await pool.query(`
            SELECT t.*,
                   COALESCE(u.name, c.pppoe_username, 'Umum') as customer_name,
                   u.phone as customer_phone,
                   c.pppoe_username,
                   c.address as customer_address
            FROM SupportTickets t
            LEFT JOIN Customers c ON t.customer_id = c.id
            LEFT JOIN Users u ON c.user_id = u.id
            ORDER BY t.created_at DESC
        `);
        return NextResponse.json({ tickets: rows });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}

export async function POST(req: Request) {
    try {
        await ensureSchema();
        const body = await req.json();
        const { customer_id, subject, description, priority } = body;

        if (!subject) {
            return NextResponse.json({ error: 'Judul gangguan wajib diisi' }, { status: 400 });
        }

        const [result]: any = await pool.query(
            'INSERT INTO SupportTickets (customer_id, subject, description, priority) VALUES (?, ?, ?, ?)',
            [customer_id || null, subject, description || '', priority || 'MEDIUM']
        );

        return NextResponse.json({ success: true, id: result.insertId });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}

export async function PUT(req: Request) {
    try {
        await ensureSchema();
        const body = await req.json();
        const { id, status, priority, technician_notes } = body;
        if (!id) return NextResponse.json({ error: 'ID tiket wajib diisi' }, { status: 400 });

        const sets: string[] = [];
        const params: any[] = [];
        if (status) { sets.push('status = ?'); params.push(status); }
        if (priority) { sets.push('priority = ?'); params.push(priority); }
        if (technician_notes !== undefined) { sets.push('technician_notes = ?'); params.push(technician_notes); }

        if (sets.length === 0) {
            return NextResponse.json({ error: 'Tidak ada data yang diubah' }, { status: 400 });
        }

        params.push(id);
        await pool.query(`UPDATE SupportTickets SET ${sets.join(', ')} WHERE id = ?`, params);
        return NextResponse.json({ success: true });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}

export async function DELETE(req: Request) {
    try {
        const { searchParams } = new URL(req.url);
        const id = searchParams.get('id');
        if (!id) return NextResponse.json({ error: 'ID wajib diisi' }, { status: 400 });

        await pool.query('DELETE FROM SupportTickets WHERE id = ?', [id]);
        return NextResponse.json({ success: true });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}
