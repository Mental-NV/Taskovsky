// Independent device readback on disposable --search, --scoped-filter and --delete-filter accounts.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, option] = process.argv.slice(2);
const advanced = option === '--advanced';
const preview = option === '--preview';
const deletion = option === '--delete';
const scoped = option === '--scoped' || advanced || preview || deletion;
assert.ok(folder && (!option || scoped || option === '--rejections') && process.argv.length <= 4);
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
assert.equal(before.entities.length, deletion ? 56 : scoped ? 51 : 48);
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
    } else if (deletion) {
        const removed = before.entities.filter(e => e.kind === 'savedFilter' && e.entityId === 'R-review' ||
            e.kind === 'viewSort' && e.payload.view === 'filter' && e.payload.targetId === 'R-review');
        assert.equal(removed.length, 2);
        assert.deepEqual(current.entities, before.entities.filter(e => !removed.includes(e)));
        const response = await fetch(origin + '/v3/me/sync', {method: 'POST', redirect: 'error',
            headers: {...headers, 'Content-Type': 'application/json'},
            body: JSON.stringify({cursor: before.cursor, deviceId, mutations: []})});
        assert.equal(response.status, 200);
        const page = await response.json();
        assert.equal(page.changes.length, 1);
        const [change] = page.changes;
        assert.equal(change.sequence, current.asOfSequence);
        const byId = (a, b) => a.entityId.localeCompare(b.entityId);
        assert.deepEqual(change.entities.sort(byId), removed.map(e => ({
            ...e, version: String(BigInt(e.version) + 1n), payload: null, deleted: true
        })).sort(byId));
        console.log('Verified one delete group, both tombstones and 54 unchanged v3 entities.');
    } else {
        verifyCreations(current);
    }
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}

function verifyCreations(current) {
    assert.equal(current.entities.length, before.entities.length + (scoped ? 1 : 2));
    const records = new Map(current.entities.map(e => [e.kind + '/' + e.entityId, e]));
    assert.equal(records.size, current.entities.length);
    for (const row of before.entities) {
        const key = row.kind + '/' + row.entityId;
        assert.deepEqual(records.get(key), row);
        records.delete(key);
    }
    if (scoped) {
        assert.equal(records.size, 1);
        const [filter] = records.values();
        assert.equal(filter.kind, 'savedFilter');
        assert.match(filter.entityId, /^[a-f\d-]{36}$/);
        if (advanced) {
            assert.equal(filter.version, '2');
            assert.deepEqual(filter.payload, {name: 'Station audit', editorMode: 'advanced', match: 'any', sortOrder: '0',
                conditions: [{all: [{keyword: 'Check'}, {status: 'open'}]}, {not: {priority: 0}}]});
            console.log('Verified one twice-saved Advanced filter, nested logic, negation and 51 unchanged v3 entities.');
            return;
        }
        assert.equal(filter.version, '1');
        if (preview) {
            assert.deepEqual(filter.payload, {name: 'Harbor review', editorMode: 'normal', match: 'all', sortOrder: '0', conditions: []});
            console.log('Verified one empty Normal filter from Preview and 51 unchanged v3 entities.');
            return;
        }
        assert.deepEqual(filter.payload, {name: 'Station review', editorMode: 'normal', match: 'all', sortOrder: '0',
            conditions: [{folderId: 'R-folder'}, {tagState: 'untagged'}, {relativeSpan: {from: 0, to: 7}}]});
        console.log('Verified one folder ID, untagged state, rolling offsets and 51 unchanged v3 entities.');
        return;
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
        [{editorMode: 'advanced', conditions: [Array.from({length: 6}).reduce(child => ({not: child}), {priority: 0})]}, 'invalid_payload'],
        [{editorMode: 'advanced', conditions: [{not: {all: Array.from({length: 31}, () => ({status: 'open'}))}}]}, 'invalid_payload'],
        [{editorMode: 'advanced', conditions: [{not: {keyword: 'x'.repeat(257)}}]}, 'invalid_payload'],
        [{editorMode: 'advanced', conditions: [{not: {any: [{sharedListId: randomUUID()}, {priority: 0}]}}]}, 'invalid_reference'],
        [{editorMode: 'advanced', conditions: [{all: [{assignee: randomUUID()}, {keyword: 'Check'}]}]}, 'invalid_reference'],
        [{editorMode: undefined}, 'invalid_payload'],
        [{match: 'any'}, 'invalid_payload'],
        [{conditions: [{projectId: 'missing'}]}, 'invalid_reference'],
        [{conditions: [{tagId: 'missing'}]}, 'invalid_reference'],
        [{conditions: [{folderId: 'missing'}]}, 'invalid_reference'],
        [{conditions: [{any: [{folderId: 'A-folder'}, {projectId: 'missing'}]}]}, 'invalid_reference'],
        [{conditions: [{relativeSpan: {from: 7, to: 0}}]}, 'invalid_payload'],
        [{conditions: [{relativeSpan: {from: null, to: 31}}]}, 'invalid_payload'],
        [{conditions: [{span: {from: '2026-03-10', to: '2026-03-01'}}]}, 'invalid_payload'],
        [{conditions: [{keyword: '  '}]}, 'invalid_payload'],
        [{conditions: [{any: Array.from({length: 32}, () => ({status: 'open'}))}]}, 'invalid_payload'],
        [{conditions: [{tagState: 'untagged'}], match: 'any'}, 'invalid_payload'],
        [{conditions: [{tagState: 'tagged'}], editorMode: undefined}, 'invalid_payload']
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
    console.log('Verified', cases.length, 'rejected saved filter writes and all 48 original v3 entities.');
}
