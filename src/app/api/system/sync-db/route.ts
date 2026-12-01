import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';

async function safeAlter(sql: string) {
    try {
        await pool.query(sql);
    } catch {
        // Ignore if column/constraint already exists
    }
}

async function runDatabaseSync() {
    const syncedTables: string[] = [];

    // 1. Users (+ ensure CUSTOMER role exists in ENUM)
    await pool.query(`
        CREATE TABLE IF NOT EXISTS Users (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(255) NOT NULL,
            email VARCHAR(255) UNIQUE NOT NULL,
            password VARCHAR(255) NOT NULL,
            role ENUM('SUPERADMIN', 'ADMIN', 'KASIR', 'TEKNISI', 'PELANGGAN', 'CUSTOMER') DEFAULT 'TEKNISI',
            phone VARCHAR(30),
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )
    `);
    await safeAlter("ALTER TABLE Users MODIFY COLUMN role ENUM('SUPERADMIN', 'ADMIN', 'KASIR', 'TEKNISI', 'PELANGGAN', 'CUSTOMER') DEFAULT 'TEKNISI'");
    syncedTables.push('Users');

    // 2. Routers
    await pool.query(`
        CREATE TABLE IF NOT EXISTS Routers (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(255) NOT NULL,
            ip_address VARCHAR(255) NOT NULL,
            api_port INT DEFAULT 8728,
            username VARCHAR(255) NOT NULL,
            password VARCHAR(255) NOT NULL,
            isolir_profile VARCHAR(100) DEFAULT 'ISOLIR',
            status ENUM('ONLINE', 'OFFLINE') DEFAULT 'OFFLINE',
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    `);
    await safeAlter("ALTER TABLE Routers ADD COLUMN isolir_profile VARCHAR(100) DEFAULT 'ISOLIR'");
    syncedTables.push('Routers');

    // 3. Packages
    await pool.query(`
        CREATE TABLE IF NOT EXISTS Packages (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(255) NOT NULL,
            price DECIMAL(12,2) NOT NULL,
            bandwidth_limit VARCHAR(50) NOT NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    `);
    syncedTables.push('Packages');

    // 4. ODPs (FTTH Map)
    await pool.query(`
        CREATE TABLE IF NOT EXISTS ODPs (
            id INT AUTO_INCREMENT PRIMARY KEY,
            name VARCHAR(150) NOT NULL,
            latitude VARCHAR(50),
            longitude VARCHAR(50),
            capacity INT DEFAULT 8,
            parent_id INT NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    `);
    await safeAlter('ALTER TABLE ODPs ADD COLUMN parent_id INT NULL');
    syncedTables.push('ODPs');

    // 5. Customers (with FTTH, OLT, & Map columns)
    await pool.query(`
        CREATE TABLE IF NOT EXISTS Customers (
            id INT AUTO_INCREMENT PRIMARY KEY,
            user_id INT NOT NULL,
            router_id INT,
            package_id INT,
            pppoe_username VARCHAR(255) UNIQUE,
            pppoe_password VARCHAR(255),
            status ENUM('ACTIVE', 'ISOLATED', 'DELETED') DEFAULT 'ACTIVE',
            due_date INT DEFAULT 10,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    `);
    const customerColumns = [
        "ALTER TABLE Customers MODIFY COLUMN status ENUM('ACTIVE', 'ISOLATED', 'DELETED') DEFAULT 'ACTIVE'",
        "ALTER TABLE Customers ADD COLUMN connection_type ENUM('PPPOE', 'STATIC', 'DHCP') DEFAULT 'PPPOE'",
        'ALTER TABLE Customers ADD COLUMN remote_address VARCHAR(45)',
        'ALTER TABLE Customers ADD COLUMN mac_address VARCHAR(17)',
        'ALTER TABLE Customers ADD COLUMN odp_id INT NULL',
        'ALTER TABLE Customers ADD COLUMN latitude VARCHAR(50)',
        'ALTER TABLE Customers ADD COLUMN longitude VARCHAR(50)',
        'ALTER TABLE Customers ADD COLUMN address TEXT',
        'ALTER TABLE Customers ADD COLUMN rx FLOAT DEFAULT -22.5',
        'ALTER TABLE Customers ADD COLUMN tx FLOAT DEFAULT 2.1',
        "ALTER TABLE Customers ADD COLUMN olt_name VARCHAR(100) DEFAULT '01-OLT'",
        "ALTER TABLE Customers ADD COLUMN olt_type VARCHAR(50) DEFAULT 'EPON'",
        'ALTER TABLE Customers ADD COLUMN onu_id VARCHAR(50)',
        'ALTER TABLE Customers ADD COLUMN onu_mac VARCHAR(50)',
        "ALTER TABLE Customers ADD COLUMN payment_status ENUM('paid', 'unpaid') DEFAULT 'unpaid'",
        'ALTER TABLE Customers ADD COLUMN last_disconnect DATETIME NULL',
    ];
    for (const sql of customerColumns) await safeAlter(sql);
    syncedTables.push('Customers');

    // 6. Invoices (with Cashier payment_method & cashier_name)
    await pool.query(`
        CREATE TABLE IF NOT EXISTS Invoices (
            id INT AUTO_INCREMENT PRIMARY KEY,
            customer_id INT NOT NULL,
            amount DECIMAL(12,2) NOT NULL,
            status ENUM('UNPAID', 'PAID') DEFAULT 'UNPAID',
            billing_month VARCHAR(7),
            paid_at TIMESTAMP NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    `);
    await safeAlter("ALTER TABLE Invoices ADD COLUMN payment_method VARCHAR(50) DEFAULT 'TUNAI'");
    await safeAlter('ALTER TABLE Invoices ADD COLUMN cashier_name VARCHAR(100)');
    syncedTables.push('Invoices');

    // 7. SupportTickets (Perbaikan Gangguan)
    await pool.query(`
        CREATE TABLE IF NOT EXISTS SupportTickets (
            id INT AUTO_INCREMENT PRIMARY KEY,
            customer_id INT NULL,
            subject VARCHAR(255) NOT NULL,
            description TEXT,
            technician_notes TEXT,
            status ENUM('OPEN', 'IN_PROGRESS', 'RESOLVED', 'CLOSED') DEFAULT 'OPEN',
            priority ENUM('LOW', 'MEDIUM', 'HIGH', 'CRITICAL') DEFAULT 'MEDIUM',
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )
    `);
    await safeAlter('ALTER TABLE SupportTickets ADD COLUMN technician_notes TEXT');
    syncedTables.push('SupportTickets');

    // 8. ActivityLogs
    await pool.query(`
        CREATE TABLE IF NOT EXISTS ActivityLogs (
            id INT AUTO_INCREMENT PRIMARY KEY,
            action VARCHAR(255) NOT NULL,
            description TEXT,
            color VARCHAR(50) DEFAULT 'text-slate-400',
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    `);
    syncedTables.push('ActivityLogs');

    // 9. Settings (+ default keys for Android & Cloud Sync)
    await pool.query(`
        CREATE TABLE IF NOT EXISTS Settings (
            \`key\` VARCHAR(100) PRIMARY KEY,
            \`value\` LONGTEXT
        )
    `);
    await safeAlter('ALTER TABLE Settings MODIFY COLUMN `value` LONGTEXT');
    const defaultSettings = [
        ['company_name', 'JARFI WIFI'],
        ['company_address', 'Jl. Raya Utama'],
        ['company_whatsapp', '085655620979'],
        ['company_email', 'cs@jarfi.net'],
        ['payment_info', 'Transfer / DANA: 085655620979 a/n Supriyanto Abadi Jaya'],
        ['auto_isolate', '1'],
        ['neon_db_url', ''],
        ['sheets_webhook_url', ''],
    ];
    for (const [k, v] of defaultSettings) {
        await pool.query('INSERT IGNORE INTO Settings (`key`, `value`) VALUES (?, ?)', [k, v]);
    }
    syncedTables.push('Settings');

    return syncedTables;
}

export async function GET() {
    try {
        const tables = await runDatabaseSync();
        return NextResponse.json({
            success: true,
            database: 'connected',
            android_api_ready: true,
            tables_synced: tables,
            timestamp: new Date().toISOString(),
        });
    } catch (error: any) {
        return NextResponse.json({ success: false, error: error.message }, { status: 500 });
    }
}

export async function POST() {
    return GET();
}
