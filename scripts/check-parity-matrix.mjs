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
const editing = history[0] === '--editor';
const ordering = history[0] === '--order';
const capture = history[0] === '--capture';
const legacy = history[0] === '--legacy';
const before = read(legacy ? 'v1.json' : 'populated.json');
assert.equal(before.entities.length, legacy ? 5 : capture ? 2 : ordering ? 7 : 8);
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
    } else if (capture) await checkCreation(current);
    else if (editing) await checkEditor(current);
    else if (ordering) await checkOrder(current);
    else await checkHistory(current);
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

async function readChanges() {
    const response = await fetch(origin + '/v3/me/sync', {method: 'POST', redirect: 'error',
        headers: {...headers, 'Content-Type': 'application/json'},
        body: JSON.stringify({cursor: before.cursor, deviceId, mutations: []})});
    assert.equal(response.status, 200);
    const {changes} = await response.json();
    return changes;
}

async function checkCreation(current) {
    assert.deepEqual(history, ['--capture']);
    assert.equal(before.generation, current.generation);
    const changes = await readChanges();
    assert.equal(changes.length, 5);
    assert.equal(changes.at(-1).sequence, current.asOfSequence);
    const rows = changes.flatMap(c => c.entities);
    assert.equal(rows.length, 5);
    const tasks = rows.filter(e => e.kind === 'task');
    const settings = rows.filter(e => e.kind === 'matrixSettings');
    const id = tasks[0].entityId;
    assert.match(id, /^[a-f0-9-]{36}$/);
    const projectId = before.entities.find(e => e.kind === 'project').entityId;
    const time = tasks[2].payload.completedAt;
    assert.match(time, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/);
    const raw = {projectId, title: 'Call harbormaster', content: '', status: 'open', lifecycle: 'active',
        priority: 0, schedule: null, completedAt: null, checklist: [], reminders: [], parentId: null, columnId: null,
        tagIds: [], sortOrder: '0', siblingOrder: '0', cardOrder: '0', itemType: 'task', pinned: false, progress: 0};
    const edited = {...raw, title: 'Call harbor control'};
    const expected = [raw, edited, {...edited, status: 'completed', completedAt: time}];
    assert.deepEqual(tasks, expected.map((payload, i) => ({
        entityId: id, kind: 'task', deleted: false, schemaVersion: 3, version: String(i + 1), payload
    })));
    const quadrants = [5, 3, 1, 0].map((p, i) => ({level: i + 1, name: '', emoji: '', sort: 'date',
        manualOrder: [], priority: [p], dates: []}));
    assert.deepEqual(settings, [false, true].map((showCompleted, i) => ({
        entityId: 'matrix', kind: 'matrixSettings', deleted: false, schemaVersion: 3,
        version: String(i + 1), payload: {showCompleted, quadrants}
    })));
    assert.deepEqual(current.entities.filter(e => e.entityId !== id && e.kind !== 'matrixSettings'), before.entities);
    assert.deepEqual(current.entities.filter(e => e.entityId === id), [tasks[2]]);
    assert.deepEqual(current.entities.filter(e => e.kind === 'matrixSettings'), [settings[1]]);
    console.log('Verified creation, title change and completion of one Matrix task, both visibility changes and intact controls.');
}

async function checkEditor(current) {
    assert.deepEqual(history, ['--editor']);
    assert.equal(before.generation, current.generation);
    const tasks = entities => entities.filter(e => e.kind !== 'matrixSettings');
    assert.deepEqual(tasks(current.entities), tasks(before.entities));
    const changes = await readChanges();
    const seed = before.entities.find(e => e.kind === 'matrixSettings');
    const named = {name: 'Later at the dock', emoji: '⚓'};
    const scope = {projectIds: [], folderIds: [], tagIds: [], types: [], tagged: false, untagged: false};
    const edits = [
        named,
        {...named, dates: ['undated', 'today'], scope: {...scope, folderIds: ['Q-folder'], tagIds: ['Q-tag'],
            types: ['task'], datePresets: ['thisWeek'], dateSpan: {from: -1, to: 7}}},
        {scope}
    ];
    assert.equal(changes.length, edits.length);
    for (const [i, delta] of edits.entries()) {
        const expected = structuredClone(seed);
        expected.version = String(i + 2);
        Object.assign(expected.payload.quadrants[3], delta);
        assert.deepEqual(changes[i].entities, [expected]);
    }
    assert.equal(changes.at(-1).sequence, current.asOfSequence);
    assert.deepEqual(current.entities.filter(e => e.kind === 'matrixSettings'), changes.at(-1).entities);
    console.log('Verified Matrix name, scope and Restore. All seven controls and saved order remain unchanged.');
}

async function checkOrder(current) {
    assert.deepEqual(history, ['--order']);
    assert.equal(before.generation, current.generation);
    assert.deepEqual(current.entities.filter(e => e.kind !== 'matrixSettings'), before.entities);
    const changes = await readChanges();
    const tag = {groupBy: 'tag', orderBy: 'tag', taskIds: ['R-pier', 'R-gate', 'R-hinge', 'R-plain']};
    const other = {groupBy: 'none', orderBy: 'date', taskIds: ['R-gate', 'R-plain', 'R-hinge', 'R-pier']};
    const states = [
        ['tag', 'date', []], ['tag', 'tag', []], ['tag', 'tag', [tag]],
        ...['tag', 'date', 'project', 'priority', 'none'].map(group => [group, 'title', [tag]]),
        ['none', 'date', [tag]], ['none', 'date', [tag, other]], ['none', 'date', [tag]],
        ['tag', 'date', [tag]], ['tag', 'tag', [tag]], ['tag', 'tag', []]
    ];
    assert.equal(changes.length, states.length);
    for (const [i, [groupBy, orderBy, orders]] of states.entries()) {
        const quadrants = [5, 3, 1, 0].map((p, j) => ({level: j + 1, name: '', emoji: '', sort: 'date',
            manualOrder: [], priority: [p], dates: []}));
        quadrants[3].sort = orderBy === 'tag' ? 'date' : orderBy;
        quadrants[3].presentation = {groupBy, orderBy, orders};
        assert.deepEqual(changes[i].entities, [{
            entityId: 'matrix', kind: 'matrixSettings', deleted: false, schemaVersion: 3,
            version: String(i + 1), payload: {showCompleted: true, quadrants}
        }]);
    }
    assert.equal(changes.at(-1).sequence, current.asOfSequence);
    assert.deepEqual(current.entities.filter(e => e.kind === 'matrixSettings'), changes.at(-1).entities);
    console.log('Verified 14 Matrix settings versions and both resets. All seven original images are unchanged.');
}

async function checkHistory(current) {
    assert.deepEqual(current.entities.filter(e => e.kind !== 'matrixSettings'), before.entities);
    const changes = await readChanges();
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
