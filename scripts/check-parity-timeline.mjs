// Read a fresh device snapshot after one disposable Mac Timeline test.
// The fixture folder holds both the original v3 image and the synthetic login.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [mode, folder] = process.argv.slice(2);
assert.ok(['tray', 'navigation', 'display', 'sections', 'blocks'].includes(mode) && folder);
const read = name => JSON.parse(readFileSync(join(folder, name)));
const {email, password, accountId, inboxId, origin} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
assert.equal(before.nextPageToken, null);
assert.equal(before.entities.length, mode === 'sections' ? 12 : ['display', 'blocks'].includes(mode) ? 9 : 8);
function changed(kind, id, version = 1) {
    const row = before.entities.find(e => e.kind === kind && e.entityId === id);
    assert.equal(row.version, String(version));
    row.version = String(version + 1);
    return row.payload;
}
const inbox = changed('project', inboxId);
assert.equal(inbox.isInbox, true);
assert.equal(inbox.layout, 'list');
inbox.layout = 'timeline';
if (mode === 'tray') {
    for (const [id, start] of [['L-check', '2026-03-03'], ['L-meter', '2026-03-04']]) {
        const task = changed('task', id);
        assert.equal(task.schedule, null);
        task.schedule = {mode: 'allDay', start, due: null, timeZone: null};
    }
}
if (mode === 'blocks') {
    const map = changed('task', 'T-map');
    assert.equal(map.columnId, 'T-desk');
    assert.equal(map.schedule.mode, 'floating');
    changed('task', 'T-map', 2);
    Object.assign(map.schedule, {start: '2026-03-06T08:00:00', due: '2026-03-12T16:00:00'});
    const tide = changed('task', 'T-tide');
    changed('task', 'T-tide', 2);
    Object.assign(tide.schedule, {start: '2026-03-05', due: '2026-03-06'});
}
if (mode === 'sections') {
    changed('column', 'T-desk').name = 'Bridge';
    changed('task', 'T-done', 2).columnId = 'T-desk';
    for (const [id, version] of [['T-tide', 1], ['T-returned', 2]]) {
        Object.assign(changed('task', id, version), {columnId: null, lifecycle: 'trash'});
    }
}
const session = await fetch(origin + '/v1/sessions', {method: 'POST', redirect: 'error',
    headers: {'Content-Type': 'application/json'}, body: JSON.stringify({email, password, deviceId: randomUUID()})});
assert.equal(session.status, 200);
const {accessToken, account} = await session.json();
const headers = {Authorization: 'Bearer ' + accessToken};
try {
    assert.equal(account.accountId, accountId);
    const response = await fetch(origin + '/v3/me/snapshot', {headers, redirect: 'error'});
    assert.equal(response.status, 200);
    const fresh = await response.json();
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, before.entities.length);
    const removed = new Set();
    if (mode === 'sections') {
        for (const id of ['T-source', 'T-empty', 'T-fog']) {
            assert.ok(!fresh.entities.some(row => row.entityId === id));
            removed.add(id);
        }
        const columns = fresh.entities.filter(e => e.kind === 'column')
            .sort((a, b) => Number(BigInt(a.payload.sortOrder) - BigInt(b.payload.sortOrder)));
        assert.deepEqual(columns.map(c => c.payload.name), ['Port', 'Bridge', 'Starboard', 'Offshore']);
        assert.equal(new Set(columns.map(c => c.payload.sortOrder)).size, 4);
        assert.equal(new Set(columns.map(c => c.entityId)).size, 4);
        for (const column of columns) {
            if (column.entityId === 'T-desk') continue;
            assert.equal(column.payload.projectId, inboxId);
            assert.equal(column.version, '1');
            assert.match(column.entityId, /^[a-f\d-]{36}$/);
        }
    }
    for (const item of before.entities) {
        if (removed.has(item.entityId)) continue;
        const row = fresh.entities.find(e => e.kind === item.kind && e.entityId === item.entityId);
        assert.deepEqual(row, item);
    }
    console.log(mode, 'verified all', fresh.entities.length, 'v3 entities including versions and payloads');
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {headers, method: 'DELETE', redirect: 'error'});
    assert.equal(closed.status, 204);
}
