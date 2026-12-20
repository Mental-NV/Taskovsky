// Run only with the disposable TaskovskyNet fixture on port 55433.
import assert from 'node:assert/strict';
import {execFileSync, spawn} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {once} from 'node:events';
import {existsSync, mkdtempSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';

const repo = fileURLToPath(new URL('../', import.meta.url));
const reference = fileURLToPath(new URL('../../TaskovskyNet', import.meta.url));
const pin = 'b4c6ce0533d97a83ac60b3f542e4bbab5270cf59';
const source = execFileSync('git', ['-C', reference, 'show', pin + ':tests/contract/fault-proxy.mjs']);
const work = mkdtempSync(join(tmpdir(), 'taskovsky-proxy-'));
try {
    const file = join(work, 'fault-proxy.mjs');
    writeFileSync(file, source);
    const {faultProxy} = await import(pathToFileURL(file));
    const secret = randomUUID();
    const proxy = faultProxy('http://127.0.0.1:55433', 'Basic ' + Buffer.from('QA\\reader:' + secret).toString('base64'));
    proxy.arm();
    proxy.holdNextRefresh();
    proxy.server.listen(0, '127.0.0.1');
    await once(proxy.server, 'listening');
    const barrier = setInterval(() => {
        if (!proxy.refreshHeld) return;
        const marker = join(work, 'held');
        if (!existsSync(marker)) writeFileSync(marker, '');
        if (existsSync(join(work, 'release'))) proxy.releaseRefresh();
    }, 20);
    try {
        const test = spawn('swift', ['test', '--disable-sandbox', '--filter', 'ConnectionTests/testProxyRestartAndLostReply'],
            {cwd: repo, stdio: 'inherit', env: {...process.env,
                TASKOVSKY_DISPOSABLE_PROXY: String(proxy.server.address().port),
                TASKOVSKY_PROXY_BARRIER: work,
                TASKOVSKY_DISPOSABLE_PROXY_SECRET: secret}});
        const [code] = await once(test, 'exit');
        console.log('Forwarded paths:', proxy.forwarded.map(row => row.path + ':' + row.entityIds.length).join(' '));
        console.log('Dropped', proxy.dropped?.status, 'replayed', proxy.replayed);
        assert.equal(code, 0);
        assert.equal(proxy.dropped?.status, 200);
        assert.equal(proxy.replayed, true);
        assert.ok(existsSync(join(work, 'release')));
        assert.equal(proxy.forwarded.filter(row => row.path === '/health/ready').length, 1);
        for (const path of ['/v1/accounts', '/v1/sessions', '/v1/sessions/refresh', '/v1/sessions/current'])
            assert.ok(proxy.forwarded.some(row => row.path === path), path);
        const writes = proxy.forwarded.filter(row => row.entityIds.length).map(row => row.entityIds);
        assert.equal(writes.length, 2);
        assert.deepEqual(writes[0], writes[1]);
        const refresh = proxy.forwarded.findIndex(row => row.path === '/v1/sessions/refresh');
        assert.equal(proxy.forwarded.slice(0, refresh).filter(row => row.entityIds.length).length, 1);
        console.log('Verified authenticated loopback routing and exactly one replay after restart.');
    } finally {
        clearInterval(barrier);
        proxy.server.close();
        proxy.server.closeAllConnections();
    }
} finally { rmSync(work, {recursive: true, force: true}); }
