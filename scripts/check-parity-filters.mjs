// Fresh device readback for testNormalSavedFilterSearchSidebarOfflineRestartAndReplay.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, option] = process.argv.slice(2);
assert.ok(folder && (!option || option === '--rejections') && process.argv.length <= 4);
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
assert.equal(before.entities.length, 48);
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
    if (option === '--rejections') {
        assert.deepEqual(current.entities, before.entities);
        await rejectInvalidFilters(current);
    } else {
        verifyCreations(current);
    }
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}

function verifyCreations(current) {
    assert.equal(current.entities.length, before.entities.length + 2);
    const records = new Map(current.entities.map(e => [e.kind + '/' + e.entityId, e]));
    assert.equal(records.size, current.entities.length);
    for (const row of before.entities) {
        const key = row.kind + '/' + row.entityId;
        assert.deepEqual(records.get(key), row);
        records.delete(key);
    }
    const names = new Set(['💼Harbor review', 'Watch']);
    for (const row of records.values()) {
        assert.equal(row.kind, 'savedFilter');
        assert.match(row.entityId, /^[a-f\d-]{36}$/);
        assert.equal(row.version, '1');
        assert.ok(names.delete(row.payload.name));
        assert.deepEqual(row.payload, {name: row.payload.name, editorMode: 'normal', sortOrder: '0', match: 'all', conditions: []});
    }
    assert.equal(names.size, 0);
    console.log('Verified two distinct Normal filters and 48 unchanged v3 entities.');
}

// Only run this mode on an untouched, separate --search account. Rejected
// requests have receipts of their own, even when the entity set is unchanged.
async function rejectInvalidFilters(current) {
    const definition = {match: 'all', sortOrder: '0', name: 'Harbor', editorMode: 'normal', conditions: []};
    const cases = [
        [{name: ''}, 'invalid_payload'],
        [{name: '  '}, 'invalid_payload'],
        [{name: '#Harbor'}, 'invalid_payload'],
        [{name: 'xyz/'}, 'invalid_payload'],
        [{name: '💼' + 'a'.repeat(63)}, 'invalid_payload'],
        [{name: 'On site'}, 'invalid_transition'],
        [{editorMode: 'advanced'}, 'invalid_payload'],
        [{editorMode: undefined}, 'invalid_payload'],
        [{match: 'any'}, 'invalid_payload'],
        [{conditions: [{projectId: 'missing'}]}, 'invalid_reference'],
        [{conditions: [{tagId: 'missing'}]}, 'invalid_reference']
    ];
    const mutations = cases.map(([values]) => ({
        entityId: randomUUID(), kind: 'savedFilter', payload: {...definition, ...values}, baseVersion: null,
        schemaVersion: 3, operation: 'put', dependsOn: [], mutationId: randomUUID()
    }));
    const response = await fetch(origin + '/v3/me/sync', {method: 'POST', redirect: 'error',
        headers: {...headers, 'Content-Type': 'application/json'},
        body: JSON.stringify({cursor: current.cursor, deviceId, mutations})});
    assert.equal(response.status, 200);
    const page = await response.json();
    assert.deepEqual(page.results.map(row => row.mutationId), mutations.map(row => row.mutationId));
    assert.deepEqual(page.results.map(row => row.error?.code), cases.map(([, code]) => code));
    assert.deepEqual(page.changes, []);
    const reply = await fetch(origin + '/v3/me/snapshot', {headers, redirect: 'error'});
    assert.equal(reply.status, 200);
    const after = await reply.json();
    assert.equal(after.nextPageToken, null);
    assert.deepEqual(after.entities, current.entities);
    console.log('Verified 11 rejected saved filter writes and all 48 original v3 entities.');
}
