// Fresh device against a disposable --matrix account. Check the complete history, including retries.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, ...history] = process.argv.slice(2);
assert.ok(folder && history.length);
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const legacy = history[0] === '--legacy';
const before = read(legacy ? 'v1.json' : 'populated.json');
assert.equal(before.entities.length, legacy ? 5 : 8);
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
    if (legacy) {
        assert.deepEqual(history, ['--legacy']);
        checkUpgrade(current);
    } else await checkHistory(current);
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}

function checkUpgrade(current) {
    assert.notEqual(current.generation, before.generation);
    assert.equal(current.entities.length, before.entities.length + 1);
    const expected = before.entities.map(e => {
        const payload = e.kind === 'project'
            ? {...e.payload, groupId: null, listType: 'mixed', layout: 'list', emoji: '', showInSmartLists: true, pinned: false}
            : {...e.payload, tagIds: [], columnId: null, parentId: null, cardOrder: e.payload.sortOrder,
                siblingOrder: e.payload.sortOrder, itemType: 'task', progress: 0, pinned: false};
        return {...e, schemaVersion: 3, payload};
    });
    assert.deepEqual(current.entities.filter(e => e.kind !== 'matrixSettings'), expected);
    const quadrants = [1, 2, 3, 4].map(level => ({
        level, name: '', emoji: '', sort: 'date', manualOrder: [], priority: level <= 2 ? [5, 3] : [1, 0],
        dates: level % 2 ? ['overdue', 'today', 'tomorrow'] : ['undated', 'later']
    }));
    assert.deepEqual(current.entities.filter(e => e.kind === 'matrixSettings'), [{
        kind: 'matrixSettings', schemaVersion: 3, entityId: 'matrix', version: '1', deleted: false,
        payload: {showCompleted: false, quadrants}
    }]);
    console.log('Verified the migrated preset and all five v1 records with only the required upgrade fields added.');
}

async function checkHistory(current) {
    assert.deepEqual(current.entities.filter(e => e.kind !== 'matrixSettings'), before.entities);
    const response = await fetch(origin + '/v3/me/sync', {method: 'POST', redirect: 'error',
        headers: {...headers, 'Content-Type': 'application/json'},
        body: JSON.stringify({cursor: before.cursor, deviceId, mutations: []})});
    assert.equal(response.status, 200);
    const {changes} = await response.json();
    assert.equal(changes.length, history.length);
    let complex = false;
    let showCompleted = true;
    for (const [index, action] of history.entries()) {
        if (action === 'toggle') showCompleted = !showCompleted;
        else {
            assert.ok(['simple', 'complex'].includes(action));
            complex = action === 'complex';
        }
        const quadrants = [5, 3, 1, 0].map((priority, i) => ({
            level: i + 1, name: '', emoji: '', sort: 'date', manualOrder: [],
            priority: complex ? (i < 2 ? [5, 3] : [1, 0]) : [priority],
            dates: complex ? (i % 2 ? ['undated', 'later'] : ['overdue', 'today', 'tomorrow']) : []
        }));
        assert.deepEqual(changes[index].entities, [{
            kind: 'matrixSettings', schemaVersion: 3, entityId: 'matrix', version: String(index + 1),
            deleted: false, payload: {showCompleted, quadrants}
        }]);
    }
    assert.equal(changes.at(-1).sequence, current.asOfSequence);
    assert.deepEqual(current.entities.filter(e => e.kind === 'matrixSettings'), changes.at(-1).entities);
    console.log('Verified ' + changes.length + ' Matrix changes. All eight original images are unchanged.');
}
