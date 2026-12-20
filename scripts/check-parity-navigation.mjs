// Extend only a fresh, synthetic seed-parity-fixture.mjs account. Use a new
// device for each inspection so the Mac session remains live.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [mode, folder] = process.argv.slice(2);
assert.ok(['seed', 'remove', 'check'].includes(mode) && folder);
const origin = 'http://127.0.0.1:55433';
const account = JSON.parse(readFileSync(join(folder, 'account.json')));
assert.equal(account.origin, origin);
assert.match(account.email, /^[a-f\d-]{36}@example\.invalid$/);
const deviceId = randomUUID();
let token;
async function request(path, body) {
    const reply = await fetch(origin + path, {redirect: 'error', method: body ? 'POST' : 'GET',
        headers: {'Content-Type': 'application/json', ...(token && {Authorization: 'Bearer ' + token})},
        body: JSON.stringify(body)});
    assert.equal(reply.status, 200, path);
    return reply.json();
}
const session = await request('/v1/sessions', {deviceId, email: account.email, password: account.password});
token = session.accessToken;
try {
    assert.equal(session.account.accountId, account.accountId);
    const snapshot = () => request('/v3/me/snapshot');
    const before = await snapshot();
    assert.equal(before.nextPageToken, null);
    const projectId = 'A-empty';
    const find = (page, id) => page.entities.find(e => e.kind === 'task' && e.entityId === id);
    assert.equal(before.entities.find(e => e.entityId === projectId)?.payload.name, 'Someday');
    const task = (entityId, payload, baseVersion = null) => ({
        entityId, kind: 'task', operation: 'put', mutationId: randomUUID(), dependsOn: [], payload,
        baseVersion, schemaVersion: 3
    });
    const mutations = [];
    if (mode === 'seed') {
        assert.equal(before.entities.length, 41);
        const sample = find(before, 'A-Inbox').payload;
        for (let i = 1; i <= 72; i++) {
            const order = String(i);
            const id = 'nav-' + order;
            const parentId = i === 2 || i === 3 ? 'nav-1' : i === 39 ? 'nav-38' : null;
            mutations.push(task(id, {...sample, projectId, parentId,
                title: 'Station ' + order.padStart(2, '0'), content: '**Station** ' + order + '\r\nМаршрут 🌲',
                tagIds: [], pinned: false, sortOrder: order, siblingOrder: order, cardOrder: order}));
        }
    }
    if (mode === 'remove') {
        const original = find(before, 'nav-39');
        assert.equal(original.version, '1');
        assert.equal(original.payload.projectId, projectId);
        assert.equal(original.payload.parentId, 'nav-38');
        mutations.push(task(original.entityId, {...original.payload, lifecycle: 'trash'}, original.version));
    }
    if (mutations.length) {
        const page = await request('/v3/me/sync', {cursor: before.cursor, deviceId, mutations});
        assert.equal(page.results.length, mutations.length);
        assert.deepEqual(page.results.filter(item => item.status !== 'accepted'), []);
    }
    const after = await snapshot();
    assert.equal(after.nextPageToken, null);
    const rows = after.entities.filter(e => e.kind === 'task' && e.payload.projectId === projectId);
    assert.equal(rows.length, 72);
    assert.equal(find(after, 'nav-39').payload.lifecycle, mode === 'seed' ? 'active' : 'trash');
    for (const item of rows) {
        const removed = item.entityId === 'nav-39' && mode !== 'seed';
        assert.equal(item.version, removed ? '2' : '1');
        assert.equal(item.payload.content, '**Station** ' + item.entityId.slice(4) + '\r\nМаршрут 🌲');
    }
    console.log(mode, 'verified 72 task IDs, versions and Markdown, nav-39', find(after, 'nav-39').payload.lifecycle);
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', redirect: 'error',
        headers: {Authorization: 'Bearer ' + token}});
    assert.equal(closed.status, 204);
}
