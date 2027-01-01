// Independent device on a synthetic --repeat-skip account.
import assert from 'node:assert/strict';
import {createHash, randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, variant] = process.argv.slice(2);
assert.ok(folder && (!variant || ['--current', '--future', '--both'].includes(variant)));
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
assert.equal(before.entities.length, 5);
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
    assert.equal(changes.length, variant === '--both' ? 2 : variant ? 1 : 7);
    assert.equal(changes.at(-1).sequence, current.asOfSequence);
    const rows = changes.flatMap(group => group.entities);
    const expected = new Map(before.entities.map(e => [e.entityId, e]));
    const history = id => rows.filter(e => e.entityId === id);
    function revisions(id, values) {
        const start = expected.get(id);
        const updates = values.map((payload, i) => ({...start, payload, version: String(Number(start.version) + i + 1)}));
        assert.deepEqual(history(id), updates);
        expected.set(id, updates.at(-1));
    }
    const audit = expected.get('R-harbor').payload;
    const excluded = {...audit, excludedIndexes: [1]};
    const second = {...audit, nextIndex: 1, cursorStart: '2027-01-29'};
    const third = {...audit, nextIndex: 2, cursorStart: '2027-02-26'};
    revisions('R-harbor', variant === '--current' ? [second] : variant === '--future' ? [excluded] : [excluded, third]);
    if (!variant) {
        const {linkedTaskId, ...watch} = expected.get('R-watch').payload;
        const task = expected.get(linkedTaskId).payload;
        const advanced = {...task, schedule: {...task.schedule, start: '2027-01-29'}};
        revisions(linkedTaskId, [advanced, {...advanced, status: 'abandoned'}]);
        revisions('R-watch', [{...watch, linkedTaskId, nextIndex: 1, cursorStart: '2027-01-29'},
            {...watch, nextIndex: 2, cursorStart: null, finished: true}]);
        for (const change of changes.filter(c => c.entities.some(e => e.entityId === 'R-watch'))) {
            assert.deepEqual(change.entities.map(e => e.entityId).sort(), [linkedTaskId, 'R-watch'].sort());
        }
        const created = rows.find(e => e.kind === 'series' && !expected.has(e.entityId));
        assert.match(created.entityId, /^[\da-f-]{36}$/);
        assert.equal(created.version, '1');
        const {template, pattern} = created.payload;
        assert.equal(template.title, 'Last workday harbor audit');
        assert.deepEqual(template.schedule, audit.template.schedule);
        assert.equal(pattern.anchorZone, Intl.DateTimeFormat().resolvedOptions().timeZone);
        // No weekStart preference in this account. Core defaults to Sunday (ISO 7).
        assert.deepEqual(created.payload, {...audit, template, pattern: {...audit.pattern, weekStart: 7, anchorZone: pattern.anchorZone}});
        expected.set(created.entityId, created);
        const newRows = history(created.entityId);
        assert.deepEqual(newRows, [created,
            {...created, payload: {...second, template, pattern}, version: '2'},
            {...created, payload: {...third, template, pattern}, version: '3'}]);
        expected.set(created.entityId, newRows[2]);
        const id = 'occ_' + createHash('sha256').update(JSON.stringify([accountId, created.entityId, '1'])).digest('hex');
        const completed = history(id);
        assert.equal(completed.length, 1);
        const completedAt = completed[0].payload.completedAt;
        assert.match(completedAt, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/);
        assert.deepEqual(completed[0], {...created, kind: 'task', entityId: id,
            payload: {...template, status: 'completed', completedAt, schedule: {...template.schedule, start: '2027-01-29'}}});
        expected.set(id, completed[0]);
        assert.deepEqual(changes.at(-1).entities.map(e => e.entityId).sort(), [id, created.entityId].sort());
    }
    assert.equal(rows.length, variant ? changes.length : 10);
    assert.equal(current.entities.length, expected.size);
    for (const entity of current.entities) assert.deepEqual(entity, expected.get(entity.entityId));
    console.log('Verified %d change groups and %d full records. No history for skipped occurrences.', changes.length, expected.size);
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}
