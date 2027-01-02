// Independent v3 readback for NOTE1, NOTE2 and mixed selection. Never use the Mac session or its local cache.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, variant = '--replay'] = process.argv.slice(2);
const pasted = 'Gauge 🚲\nTide э\u0301';
const both = '- [x] Gauge 🚲\n- [x] Tide э\u0301';
const address = id => 'http://127.0.0.1:55433/webapp/#p/inbox/tasks/W-' + id;
const named = '[Mooring beta](' + address('beacon') + ')';
const firstLink = 'See ' + named;
const twoLinks = firstLink + ' and [Mooring completed](' + address('complete') + ')';
const linked = twoLinks + ' [[alpha';
const editedLog = 'Retain the opening\nMeasured in immersive view after resize';
const detachedLog = editedLog + '\nConfirmed in separate detail';
const quote = '> Watch the gauge';
const fence = quote + '\r\n\r\n```\r\n';
const closing = '\r\n```\r\n\r\n';
const filled = fence + 'pressure = 42' + closing;
const divided = filled + '---\r\n\r\n';
const tide = divided + '[Tide log](https://example.invalid/tide)';
const buoy = divided + '[Buoy data](<https://example.invalid/data(v1)>)';
const removed = divided + 'Buoy data';
const formats = new Map([
    ['--web-initial', []],
    ['--web-replay', [tide, buoy, removed, buoy, removed]],
    ['--block-initial', []],
    ['--block-replay', [quote, fence + closing, filled, divided, filled, divided]],
    ['--inline-initial', []],
    ['--inline-replay', ['::Salinity signal::']],
    ['--inline-steps', ['**', '', '**', '', '*', '', '~', '', '~~', '', '`', '', '::']
        .map(mark => mark + 'Salinity signal' + mark)],
    ['--views-initial', []],
    ['--views-replay', [editedLog, detachedLog]],
    ['--actions-initial', []],
    ['--actions-replay', ['An incorrect reading👩🏽‍🏫']],
    ['--actions-steps', ['An incorect reading👩🏽‍🏫', 'An incorrect reading👩🏽‍🏫',
        'An incorect reading👩🏽‍🏫', 'An incorrect reading👩🏽‍🏫']],
    ['--links-initial', []],
    ['--links-replay', [linked]],
    ['--links-steps', [address('beacon'), named, '[Beacon instructions](' + address('beacon') + ')',
        'Beacon instructions', '[Radio](http://127.0.0.1:55433/webapp/#p/W-bay/tasks/W-radio)', 'See [[moor',
        firstLink, 'See [[moor', firstLink, firstLink + ' and [[completed', twoLinks, linked]],
    ['--list-initial', []],
    ['--list-replay', [both]],
    ['--list-steps', [pasted, 'Salinity signal', pasted, '1. Gauge 🚲\n2. Tide э\u0301',
        '* Gauge 🚲\n* Tide э\u0301', '- [ ] Gauge 🚲\n- [ ] Tide э\u0301', '- [x] Gauge 🚲\n- [ ] Tide э\u0301',
        both, '    - [x] Gauge 🚲\n    - [x] Tide э\u0301', both]],
    ['--writing-initial', []],
    ['--writing-replay', ['**Logbook**\n## Readings']],
    ['--writing-steps', ['Logbook', '**Logbook**', 'Logbook', '**Logbook**', '**Logbook**\n/',
        '**Logbook**\n## ', '**Logbook**\n## Readings']]
]);
const batchShift = ['--shift-initial', '--shift-replay'].includes(variant);
const batchDate = ['--batch-date-initial', '--batch-date-replay'].includes(variant);
const batch = batchDate || ['--batch-initial', '--batch-medium', '--batch-reset', '--batch-replay'].includes(variant);
const conversion = ['--conversion-initial', '--converted', '--undo', '--reversed', '--conversion-replay'].includes(variant);
const filtering = ['--filter-initial', '--filter-board', '--filter-list', '--filtered'].includes(variant);
assert.ok(folder && process.argv.length <= 4 && (batchShift || batch || conversion || filtering || formats.has(variant) ||
    ['--initial', '--captured', '--moved', '--direct', '--replay'].includes(variant)));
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
    if (!batchShift && !batch && !formats.has(variant)) {
        assert.equal(expected.size, conversion ? 15 : 10);
        assert.equal(expected.get('project/N-source')?.payload.listType, 'note');
        assert.equal(expected.get('project/N-mixed')?.payload.listType, 'mixed');
        assert.equal(expected.get('project/N-archive')?.payload.archived, true);
        assert.equal(expected.get('task/N-protected')?.payload.itemType, 'note');
    }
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
    if (batchShift) {
        assert.equal(expected.size, 8);
        const pending = new Map();
        for (const key of ['W-check', 'W-change']) {
            const original = expected.get('task/' + key).payload;
            const {schedule} = original;
            const shifted = {...schedule, start: schedule.start.replace('11-29', '11-30'),
                due: schedule.due.replace('11-29', '11-30')};
            const reminders = key === 'W-check' ? [] : [{id: 'ring', anchor: 'start', offsetMinutes: -15}];
            const after = {schedule: shifted, reminders};
            pending.set(key, [after, original, after]);
        }
        for (const [id, start, due] of [
            ['W-east', '2026-03-07T15:00:00Z', '2026-03-07T15:45:00Z'],
            ['W-west', '2026-03-07T14:00:00Z', null],
            ['W-limit', '9999-12-29', '9999-12-30']
        ]) {
            const schedule = expected.get('task/' + id).payload.schedule;
            pending.set(id, [{schedule: {...schedule, start, due}}]);
        }
        if (variant === '--shift-replay') {
            for (const change of changes) {
                const id = change.entities[0].entityId;
                const next = pending.get(id)?.shift();
                assert.ok(next, 'Unexpected shift for ' + id);
                revise('task/' + id, next);
            }
            for (const remaining of pending.values()) assert.equal(remaining.length, 0);
        }
    } else if (batch) {
        assert.equal(expected.size, batchDate ? 4 : 7);
        assert.equal(expected.get('task/B-calls').payload.itemType, 'note');
        assert.equal(expected.get('task/B-done').payload.status, 'completed');
        if (variant === '--batch-date-replay') {
            // Both saves must reach the service before any part of Clear.
            const dated = new Set(['B-channel', 'B-calls']);
            const cleared = new Set([...dated, 'B-done']);
            for (const change of changes) {
                const id = change.entities[0].entityId;
                const setting = dated.size > 0;
                assert.ok((setting ? dated : cleared).delete(id));
                const schedule = setting ? {mode: 'allDay', timeZone: null, start: '2026-03-09', due: null} : null;
                revise('task/' + id, {schedule, reminders: []});
            }
            assert.equal(dated.size + cleared.size, 0);
        } else if (variant === '--batch-medium' || variant === '--batch-reset') {
            revise('task/B-channel', {priority: 3});
            if (variant === '--batch-reset') revise('task/B-channel', {priority: 0});
        } else if (variant === '--batch-replay') {
            // Different IDs can replay in either order. Require both complete images, exactly once.
            const pending = new Set(['B-channel', 'B-done']);
            for (const change of changes) {
                const id = change.entities[0].entityId;
                assert.ok(pending.delete(id));
                revise('task/' + id, {priority: 3});
            }
            assert.equal(pending.size, 0);
        }
    } else if (formats.has(variant)) {
        const web = variant.startsWith('--web-');
        if (web || variant.startsWith('--inline-') || variant.startsWith('--block-')) {
            const block = variant.startsWith('--block-');
            assert.equal(expected.size, 8);
            assert.equal(expected.get('task/W-log').payload.content,
                web ? divided + 'Tide log' : block ? 'Watch the gauge' : 'Salinity signal');
            assert.equal(expected.get('task/W-log').payload.itemType, 'note');
            assert.equal(expected.get('task/W-range').payload.content,
                web ? 'Tide log' : block ? 'Before the test\n\n```\npressure = 42\n```\n\nAfter the test' : '::Salinity signal::');
            assert.equal(expected.get('task/W-control').payload.content, 'Gauge 🚲\r\nTide э\u0301');
            assert.equal(expected.get('task/W-control').payload.progress, 40);
            assert.equal(expected.get('task/W-locked').payload.content, '<pre>e\u0301</pre>\r\n~~~');
            assert.equal(expected.get('task/W-trash').payload.lifecycle, 'trash');
            assert.equal(expected.get('project/W-archive').payload.archived, true);
        } else if (variant.startsWith('--views-')) {
            assert.equal(expected.size, 10);
            assert.equal(expected.get('task/W-log').payload.content, 'Retain the opening\nReplace this line');
            assert.equal(expected.get('task/W-log').payload.itemType, 'note');
            assert.equal(expected.get('task/W-locked').payload.content, '<pre>e\u0301</pre>\r\n~~~');
            assert.equal(expected.get('project/W-archive').payload.archived, true);
            assert.equal(expected.get('task/W-trash').payload.lifecycle, 'trash');
            assert.equal(expected.get('task/W-other').payload.progress, 40);
            assert.equal(expected.get('project/W-board').payload.layout, 'board');
        } else if (variant.startsWith('--actions-')) {
            assert.equal(expected.size, 4);
            assert.equal(expected.get('task/W-log').payload.content, 'An incorect reading');
            assert.equal(expected.get('task/W-log').payload.itemType, 'note');
            assert.equal(expected.get('task/W-spell').payload.progress, 40);
            assert.equal(expected.get('task/W-styled').payload.content, '**wind** e\u0301\r\nAn incorect reading');
        } else if (variant.startsWith('--links-')) {
            assert.equal(expected.size, 11);
            assert.equal(expected.get('task/W-links').payload.content, '');
            assert.equal(expected.get('task/W-beacon').payload.progress, 40);
            assert.equal(expected.get('task/W-complete').payload.status, 'completed');
            assert.equal(expected.get('task/W-trash').payload.lifecycle, 'trash');
            assert.equal(expected.get('project/W-archive').payload.archived, true);
        } else if (variant.startsWith('--list-')) {
            assert.equal(expected.size, 5);
            assert.equal(expected.get('task/W-source').payload.content, pasted);
            assert.equal(expected.get('task/W-log').payload.content, 'Salinity signal');
            assert.equal(expected.get('task/W-log').payload.itemType, 'note');
            assert.equal(expected.get('task/W-control').payload.progress, 40);
        } else {
            assert.equal(expected.size, 2);
            assert.equal(expected.get('task/W-log').payload.content, '');
        }
        for (const content of formats.get(variant)) revise(variant.startsWith('--links-') ? 'task/W-links' : 'task/W-log', {content});
        if (variant === '--views-replay') {
            const original = ['- [ ] Opening entry', ...Array.from({length: 64}, (_, i) =>
                'Tide reading ' + String(i + 1).padStart(2, '0')), '- [x] Final entry'].join('\n');
            assert.equal(expected.get('task/W-tide').payload.content, original);
            revise('task/W-tide', {content: original + ' verified'});
        }
    } else if (filtering) {
        const note = expected.get('task/N-station').payload;
        const task = expected.get('task/N-radio').payload;
        assert.equal(task.title, note.title);
        assert.equal(note.title, 'Station names');
        assert.equal(note.itemType, 'note');
        assert.equal(task.itemType, 'task');
        assert.equal(note.projectId, 'N-mixed');
        assert.equal(task.projectId, note.projectId);
        if (variant !== '--filter-initial') revise('project/N-mixed', {layout: 'board'});
        if (variant === '--filter-list' || variant === '--filtered') revise('project/N-mixed', {layout: 'list'});
        if (variant === '--filtered') {
            const filters = current.entities.filter(e => e.kind === 'savedFilter');
            assert.equal(filters.length, 1);
            const id = filters[0].entityId;
            assert.match(id, /^[a-f\d-]{36}$/);
            expectWrite({kind: 'savedFilter', entityId: id, version: '1', schemaVersion: 3, deleted: false, payload: {
                name: 'Harbor notes', sortOrder: '0', editorMode: 'normal', match: 'all',
                conditions: [{projectId: 'N-mixed'}, {itemType: 'note'}]
            }});
        }
    } else if (conversion) {
        const closed = expected.get('task/N-done').payload;
        assert.equal(closed.status, 'completed');
        assert.deepEqual(closed.checklist.map(c => c.title), ['Log results', 'Fill vial']);
        assert.equal(closed.reminders.length, 2);
        const converted = {...closed, itemType: 'note', status: 'open', completedAt: null, progress: 0, priority: 0,
            content: closed.content + '\r\n  \r\nFill vial\r\nLog results', checklist: [],
            schedule: {...closed.schedule, due: null}, reminders: [closed.reminders[0]]};
        if (variant === '--conversion-replay') {
            // A valid detail edit precedes conversion. Undo restores that edit.
            // Different keys can drain in different requests as predecessors clear.
            const saved = {...closed, title: 'Sample report'};
            const note = {...converted, title: saved.title};
            const due = expected.get('task/N-due').payload;
            const radio = expected.get('task/N-radio').payload;
            const pending = new Map([
                ['N-done', [saved, note, saved, note, {...note, itemType: 'task'}]],
                ['N-due', [{...due, itemType: 'note', schedule: null, reminders: []}, due]],
                ['N-radio', [{...radio, itemType: 'note', priority: 0, progress: 0}, radio]]
            ]);
            while (count < changes.length) {
                const key = changes[count].entities[0].entityId;
                const next = pending.get(key)?.shift();
                assert.ok(next, 'Unexpected write for ' + key);
                revise('task/' + key, next);
            }
            for (const remaining of pending.values()) assert.equal(remaining.length, 0);
        } else if (variant !== '--conversion-initial') {
            revise('task/N-done', converted);
            if (variant === '--undo') revise('task/N-done', closed);
            if (variant === '--reversed') revise('task/N-done', {itemType: 'task'});
        }
    } else if (variant !== '--initial') {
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
