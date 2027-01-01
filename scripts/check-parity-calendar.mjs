// Calendar visibility and opening detail are read-only. The separate replay
// fixtures allow either check-in and undo or a single timed move across DST.
import assert from 'node:assert/strict';
import {createHash, randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, variant] = process.argv.slice(2);
assert.ok(folder && (process.argv.length === 3 || process.argv.length === 4 &&
    ['--habit-replay', '--zone-replay', '--clocks'].includes(variant)));
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
if (variant === '--clocks') {
    assert.ok(before.entities.some(e => e.kind === 'task' && e.entityId === 'T-pier'));
} else if (variant === '--zone-replay') {
    assert.ok(before.entities.some(e => e.kind === 'task' && e.entityId === 'Z-handover'));
} else {
    assert.ok(before.entities.some(e => e.kind === 'countdown' && e.entityId === 'C-lamp'));
    assert.ok(before.entities.some(e => ['task', 'habit'].includes(e.kind) && e.entityId === 'C-lamp'));
}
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
    if (variant === '--habit-replay') {
        assert.ok(expected.has('habit/C-lamp'));
        const date = expected.get('countdown/C-lamp').payload.target;
        const entityId = createHash('sha256').update('C-lamp/' + date).digest('hex');
        const key = 'checkIn/' + entityId;
        assert.ok(!expected.has(key));
        assert.equal(changes.length, 2);
        for (const [index, group] of changes.entries()) {
            const row = {kind: 'checkIn', entityId, schemaVersion: 3, deleted: false, version: String(index + 1),
                payload: {habitId: 'C-lamp', date, goal: 1, value: 1 - index,
                    details: {unit: 'count', log: '', state: 'recorded'}}};
            assert.equal(group.sequence, String(BigInt(before.asOfSequence) + BigInt(index + 1)));
            assert.deepEqual(group.entities, [row]);
            expected.set(key, row);
        }
        assert.equal(current.asOfSequence, changes.at(-1).sequence);
    } else if (variant === '--zone-replay') {
        const key = 'task/Z-handover';
        const row = structuredClone(expected.get(key));
        const at = (day, hour) => new Date(2026, 2, day, hour).toISOString().replace('.000Z', 'Z');
        const schedule = day => ({mode: 'instant', timeZone: 'America/New_York', start: at(day, 11), due: at(day, 12)});
        assert.deepEqual(row.payload.schedule, schedule(7));
        row.payload.schedule = schedule(8);
        row.version = String(BigInt(row.version) + 1n);
        assert.equal(changes.length, 1);
        assert.equal(changes[0].sequence, String(BigInt(before.asOfSequence) + 1n));
        assert.equal(current.asOfSequence, changes[0].sequence);
        assert.deepEqual(changes[0].entities, [row]);
        expected.set(key, row);
    } else {
        assert.deepEqual(changes, []);
        assert.equal(current.cursor, before.cursor);
    }
    assert.equal(current.entities.length, expected.size);
    assert.deepEqual(byIdentity(current), expected);
    console.log('Verified %s and %d full records.', variant === '--habit-replay' ? 'check-in and undo' :
        variant === '--zone-replay' ? 'one handover move' : 'no Calendar writes, unchanged cursor', expected.size);
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}
