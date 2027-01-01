// Read a fresh device snapshot after one disposable Mac Timeline test.
// The fixture folder holds both the original v3 image and the synthetic login.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [mode, folder] = process.argv.slice(2);
assert.ok(['tray', 'navigation', 'display'].includes(mode) && folder);
const read = name => JSON.parse(readFileSync(join(folder, name)));
const {email, password, accountId, inboxId, origin} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
assert.equal(before.nextPageToken, null);
assert.equal(before.entities.length, mode === 'display' ? 9 : 8);
function changed(kind, id) {
    const row = before.entities.find(e => e.kind === kind && e.entityId === id);
    assert.equal(row.version, '1');
    row.version = '2';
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
    for (const item of before.entities) {
        const row = fresh.entities.find(e => e.kind === item.kind && e.entityId === item.entityId);
        assert.deepEqual(row, item);
    }
    console.log(mode, 'verified all', fresh.entities.length, 'v3 entities including versions and payloads');
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {headers, method: 'DELETE', redirect: 'error'});
    assert.equal(closed.status, 204);
}
