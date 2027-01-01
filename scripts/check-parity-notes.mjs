// Independent v3 readback for NOTE1-01. Never use the Mac session or its local cache.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, variant = '--replay'] = process.argv.slice(2);
assert.ok(folder && process.argv.length <= 4 && ['--initial', '--captured', '--moved', '--direct', '--replay'].includes(variant));
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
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
    const byIdentity = page => new Map(page.entities.map(e => [e.kind + '/' + e.entityId, e]));
    const expected = byIdentity(before);
    assert.equal(expected.size, 10);
    assert.equal(expected.get('project/N-source')?.payload.listType, 'note');
    assert.equal(expected.get('project/N-mixed')?.payload.listType, 'mixed');
    assert.equal(expected.get('project/N-archive')?.payload.archived, true);
    assert.equal(expected.get('task/N-protected')?.payload.itemType, 'note');
    const replay = variant === '--replay';
    let count = 0;
    function expectWrite(row) {
        const change = changes[count++];
        assert.ok(change, 'Missing revision ' + count);
        assert.equal(change.sequence, String(BigInt(before.asOfSequence) + BigInt(count)));
        assert.deepEqual(change.entities, [row]);
        expected.set(row.kind + '/' + row.entityId, row);
    }
    function revise(key, patch) {
        const original = expected.get(key);
        expectWrite({...original, version: String(BigInt(original.version) + 1n),
            payload: {...original.payload, ...patch}});
    }
    if (variant !== '--initial') {
        const created = current.entities.filter(e => e.kind === 'task' && e.payload.title === 'Dock bearings');
        assert.equal(created.length, 1);
        const id = created[0].entityId;
        assert.match(id, /^[a-f\d-]{36}$/);
        // The first existing root has rank 1. Capture inserts one step above it.
        const order = String(1 - 268435456);
        expectWrite({kind: 'task', entityId: id, version: '1', schemaVersion: 3, deleted: false, payload: {
            projectId: 'N-source', title: 'Dock bearings', content: '', priority: 0, status: 'open',
            lifecycle: 'active', sortOrder: order, schedule: null, completedAt: null, checklist: [], reminders: [],
            columnId: null, parentId: null, cardOrder: order, siblingOrder: order, tagIds: [], itemType: 'note',
            pinned: false, progress: 0
        }});
        if (variant !== '--captured')
            revise('task/' + id, {projectId: 'N-mixed', columnId: replay ? 'N-berth' : null});
        if (replay) revise('task/N-protected', {projectId: 'N-mixed'});
        if (replay || variant === '--direct') revise('project/N-mixed', {layout: 'board'});
    }
    assert.equal(changes.length, count);
    assert.equal(current.asOfSequence, String(BigInt(before.asOfSequence) + BigInt(count)));
    if (!count) assert.equal(current.cursor, before.cursor);
    assert.equal(current.entities.length, expected.size);
    assert.deepEqual(byIdentity(current), expected);
    console.log('Verified %d note workflow revisions and %d complete records.', count, expected.size);
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}
