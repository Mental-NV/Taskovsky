// Verify that local Calendar changes never issue a durable account mutation.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder] = process.argv.slice(2);
assert.ok(folder && process.argv.length === 3);
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
assert.ok(before.entities.some(e => e.kind === 'countdown' && e.entityId === 'C-lamp'));
assert.ok(before.entities.some(e => ['task', 'habit'].includes(e.kind) && e.entityId === 'C-lamp'));
assert.equal(before.nextPageToken, null);
const deviceId = randomUUID();
const session = await fetch(origin + '/v1/sessions', {method: 'POST', redirect: 'error',
    headers: {'Content-Type': 'application/json'}, body: JSON.stringify({deviceId, email, password})});
assert.equal(session.status, 200);
const {account, accessToken} = await session.json();
const headers = {Authorization: 'Bearer ' + accessToken};
try {
    assert.equal(account.accountId, accountId);
    const reply = await fetch(origin + '/v3/me/snapshot', {headers, redirect: 'error'});
    assert.equal(reply.status, 200);
    const current = await reply.json();
    assert.equal(current.nextPageToken, null);
    assert.equal(current.generation, before.generation);
    const response = await fetch(origin + '/v3/me/sync', {method: 'POST', redirect: 'error',
        headers: {...headers, 'Content-Type': 'application/json'},
        body: JSON.stringify({cursor: before.cursor, deviceId, mutations: []})});
    assert.equal(response.status, 200);
    const {changes} = await response.json();
    assert.deepEqual(changes, []);
    assert.equal(current.cursor, before.cursor);
    const byIdentity = page => new Map(page.entities.map(e => [e.kind + '/' + e.entityId, e]));
    assert.equal(current.entities.length, before.entities.length);
    assert.deepEqual(byIdentity(current), byIdentity(before));
    console.log('Verified no Calendar writes, unchanged cursor and %d full records.', current.entities.length);
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}
