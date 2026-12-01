import { NextResponse } from 'next/server';
import { pool } from '@/lib/db';
import { MikrotikService } from '@/lib/mikrotik';

async function getMikrotikByRouterId(routerId: string | number) {
    const [routers]: any = await pool.query('SELECT * FROM Routers WHERE id = ?', [routerId]);
    if (routers.length === 0) return null;
    const r = routers[0];
    return {
        router: r,
        mk: new MikrotikService({
            host: r.ip_address,
            user: r.username,
            password: r.password,
            port: r.api_port || 8728,
        }),
    };
}

// GET: List all PPPoE secrets + active status + profiles from MikroTik
export async function GET(req: Request) {
    const { searchParams } = new URL(req.url);
    const routerId = searchParams.get('router_id');
    if (!routerId) {
        return NextResponse.json({ error: 'router_id wajib diisi' }, { status: 400 });
    }

    try {
        const ctx = await getMikrotikByRouterId(routerId);
        if (!ctx) return NextResponse.json({ error: 'Router tidak ditemukan' }, { status: 404 });

        const [secrets, activeUsers, profiles] = await Promise.all([
            ctx.mk.getSecrets(),
            ctx.mk.getActiveUsers().catch(() => []),
            ctx.mk.getPPPProfiles().catch(() => []),
        ]);

        const activeMap = new Map<string, any>();
        for (const a of activeUsers) {
            if (a.name) activeMap.set(a.name, a);
        }

        const [dbCustomers]: any = await pool.query(
            'SELECT pppoe_username FROM Customers WHERE router_id = ?',
            [routerId]
        );
        const dbUserSet = new Set(dbCustomers.map((c: any) => c.pppoe_username));

        const formattedSecrets = secrets.map((s: any) => {
            const activeInfo = activeMap.get(s.name);
            return {
                id: s['.id'],
                name: s.name || '',
                password: s.password || '',
                profile: s.profile || 'default',
                service: s.service || 'pppoe',
                comment: s.comment || '',
                disabled: s.disabled === true || s.disabled === 'true',
                remote_address: s['remote-address'] || s.remoteAddress || '',
                is_online: Boolean(activeInfo),
                active_ip: activeInfo?.address || '',
                active_uptime: activeInfo?.uptime || '',
                caller_id: activeInfo?.['caller-id'] || activeInfo?.callerId || '',
                is_synced: dbUserSet.has(s.name),
            };
        });

        const formattedProfiles = profiles.map((p: any) => ({
            id: p['.id'],
            name: p.name || '',
            rate_limit: p['rate-limit'] || p.rateLimit || '',
            local_address: p['local-address'] || '',
            remote_address: p['remote-address'] || '',
        }));

        return NextResponse.json({
            router: { id: ctx.router.id, name: ctx.router.name, ip_address: ctx.router.ip_address },
            secrets: formattedSecrets,
            profiles: formattedProfiles,
        });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}

// POST: Create new PPPoE user directly on MikroTik
export async function POST(req: Request) {
    try {
        const { router_id, name, password, profile, service, comment } = await req.json();
        if (!router_id || !name || !password) {
            return NextResponse.json({ error: 'router_id, name, dan password wajib diisi' }, { status: 400 });
        }

        const ctx = await getMikrotikByRouterId(router_id);
        if (!ctx) return NextResponse.json({ error: 'Router tidak ditemukan' }, { status: 404 });

        await ctx.mk.execute(async (api) => {
            const payload: Record<string, string> = {
                name: String(name).trim(),
                password: String(password),
                profile: profile || 'default',
                service: service || 'pppoe',
            };
            if (comment) payload.comment = String(comment);
            return api.menu('/ppp/secret').add(payload);
        });

        return NextResponse.json({ success: true, message: `User PPPoE "${name}" berhasil ditambahkan ke MikroTik` });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}

// PUT: Update existing PPPoE user on MikroTik (password, profile, disabled, comment)
export async function PUT(req: Request) {
    try {
        const { router_id, name, password, profile, disabled, comment, kick_active } = await req.json();
        if (!router_id || !name) {
            return NextResponse.json({ error: 'router_id dan name wajib diisi' }, { status: 400 });
        }

        const ctx = await getMikrotikByRouterId(router_id);
        if (!ctx) return NextResponse.json({ error: 'Router tidak ditemukan' }, { status: 404 });

        await ctx.mk.execute(async (api) => {
            const secretMenu = api.menu('/ppp/secret');
            const found = await secretMenu.where('name', name).get();
            if (!found || found.length === 0) {
                throw new Error(`User PPPoE "${name}" tidak ditemukan di MikroTik`);
            }
            const params: Record<string, any> = { '.id': found[0]['.id'] };
            if (password !== undefined && password !== '') params.password = String(password);
            if (profile !== undefined && profile !== '') params.profile = String(profile);
            if (disabled !== undefined) params.disabled = disabled ? 'yes' : 'no';
            if (comment !== undefined) params.comment = String(comment);

            await secretMenu.update(params);

            if (kick_active || disabled === true) {
                const activeMenu = api.menu('/ppp/active');
                const active = await activeMenu.where('name', name).get();
                for (const a of active || []) {
                    await activeMenu.remove(a['.id']);
                }
            }
        });

        return NextResponse.json({ success: true, message: `User PPPoE "${name}" berhasil diperbarui` });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}

// DELETE: Remove PPPoE user from MikroTik and disconnect active session
export async function DELETE(req: Request) {
    try {
        const { searchParams } = new URL(req.url);
        const routerId = searchParams.get('router_id');
        const name = searchParams.get('name');

        if (!routerId || !name) {
            return NextResponse.json({ error: 'router_id dan name wajib diisi' }, { status: 400 });
        }

        const ctx = await getMikrotikByRouterId(routerId);
        if (!ctx) return NextResponse.json({ error: 'Router tidak ditemukan' }, { status: 404 });

        await ctx.mk.execute(async (api) => {
            const activeMenu = api.menu('/ppp/active');
            const active = await activeMenu.where('name', name).get();
            for (const a of active || []) {
                await activeMenu.remove(a['.id']);
            }
            const secretMenu = api.menu('/ppp/secret');
            const found = await secretMenu.where('name', name).get();
            for (const s of found || []) {
                await secretMenu.remove(s['.id']);
            }
        });

        return NextResponse.json({ success: true, message: `User PPPoE "${name}" berhasil dihapus dari MikroTik` });
    } catch (error: any) {
        return NextResponse.json({ error: error.message }, { status: 500 });
    }
}
