// Independent device on a synthetic repeat account.
import assert from 'node:assert/strict';
import {createHash, randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

const [folder, variant] = process.argv.slice(2);
const event = ['--event-drag', '--event', '--event-one', '--event-archive', '--event-restore'].includes(variant);
const scope = variant === '--scope' || variant === '--detach';
const anchors = variant === '--anchors' || variant === '--until';
const patterns = variant === '--patterns' || variant === '--leap';
assert.ok(folder && (!variant || event || scope || anchors || patterns || ['--current', '--future', '--both'].includes(variant)));
const read = file => JSON.parse(readFileSync(join(folder, file)));
const {accountId, origin, email, password} = read('account.json');
assert.equal(origin, 'http://127.0.0.1:55433');
assert.match(email, /^[a-f\d-]{36}@example\.invalid$/);
const before = read('populated.json');
assert.equal(before.entities.length, event ? 4 : scope ? 6 : anchors ? 4 : patterns ? 3 : 5);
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
    const groups = {'--event-drag': 3, '--event': 5, '--event-one': 3, '--event-archive': 1, '--event-restore': 2,
        '--scope': 4, '--anchors': 6, '--until': 2, '--patterns': 13, '--both': 2, '--leap': 2};
    assert.equal(changes.length, groups[variant] ?? (variant ? 1 : 7));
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
    function checkScope() {
        const ferry = expected.get('R-ferry');
        const linked = expected.get('R-linked').payload;
        const watch = expected.get('R-watch').payload;
        assert.deepEqual(watch.excludedIndexes, [3]);
        const index = variant === '--detach' ? 0 : 1;
        const id = 'occ_' + createHash('sha256').update(JSON.stringify([accountId, ferry.entityId, String(index)])).digest('hex');
        const detached = {...ferry, entityId: id, kind: 'task', payload: {...ferry.payload.template,
            title: 'Inspect only the Friday mooring', schedule: {...ferry.payload.template.schedule,
                start: index === 0 ? '2026-11-29' : '2026-11-30'}}};
        assert.deepEqual(history(id), [detached]);
        expected.set(id, detached);
        const members = changes.map(group => group.entities.map(e => e.entityId).sort());
        assert.deepEqual(members[0], [ferry.entityId, id].sort());
        if (variant === '--detach') {
            revisions('R-ferry', [{...ferry.payload, nextIndex: 1}]);
            assert.equal(rows.length, 2);
            return;
        }
        const original = {...ferry.payload, excludedIndexes: [1]};
        revisions('R-ferry', [original, {...original, endBeforeIndex: 2}]);
        const successors = rows.filter(e => e.kind === 'series' && e.version === '1');
        assert.equal(successors.length, 1);
        const successor = successors[0].entityId;
        assert.match(successor, /^[a-f0-9-]{36}$/);
        const start = '2026-12-01';
        const next = {...ferry, entityId: successor, payload: {...ferry.payload, count: 2, originStart: start,
            template: {...ferry.payload.template, title: 'Inspect winter moorings', schedule: {...ferry.payload.template.schedule, start}}}};
        assert.deepEqual(successors[0], next);
        expected.set(successor, next);
        assert.deepEqual(members[1], ['R-ferry', successor].sort());
        const revised = {...watch, template: {...watch.template, title: 'Inspect winter lights'}};
        const {linkedTaskId, ...unlinked} = revised;
        assert.equal(linkedTaskId, 'R-linked');
        revisions(linkedTaskId, [{...linked, title: revised.template.title}, {...linked, title: 'One dock only'}]);
        revisions('R-watch', [revised, {...unlinked, nextIndex: 2}]);
        assert.deepEqual(members.slice(2), [['R-linked', 'R-watch'], ['R-linked', 'R-watch']]);
        assert.equal(rows.length, 8);
    }
    function checkAnchors() {
        const localDay = (stamp, offset) => {
            assert.match(stamp, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/);
            const value = new Date(stamp);
            value.setDate(value.getDate() + offset);
            return [value.getFullYear(), value.getMonth() + 1, value.getDate()].map(n => String(n).padStart(2, '0')).join('-');
        };
        const base = {anchor: 'completion', anchorZone: Intl.DateTimeFormat().resolvedOptions().timeZone, weekStart: 7,
            weekdays: [], monthDays: [], months: [], ordinal: null, workday: 'none', skipWeekends: false, until: null};
        function created(title) {
            const matches = rows.filter(row => row.kind === 'series' && row.version === '1' && row.payload.template.title === title);
            assert.equal(matches.length, 1);
            const row = matches[0];
            assert.match(row.entityId, /^[\da-f-]{36}$/);
            return row;
        }
        function linked(row, linkedTaskId, interval, count, until, next, completedAt = null) {
            const template = expected.get(linkedTaskId).payload;
            const {mode, start} = template.schedule;
            const span = mode === 'floating' ? 3600 : null;
            const payload = {projectId: account.inboxId, template, originStart: start, mode, timeZone: null, span,
                frequency: 'daily', interval, pattern: {...base, until}, cursorStart: start,
                count, nextIndex: 0, finished: false, linkedTaskId};
            const advanced = {...payload, cursorStart: next.start, nextIndex: 1};
            const updates = [{...row, payload}, {...row, version: '2', payload: advanced}];
            const tasks = [template, {...template, schedule: next}];
            if (completedAt) {
                const finished = {...payload, cursorStart: null, nextIndex: 2, finished: true};
                delete finished.linkedTaskId;
                updates.push({...row, version: '3', payload: finished});
                tasks.push({...tasks.at(-1), status: 'completed', completedAt});
            }
            assert.deepEqual(history(row.entityId), updates);
            expected.set(row.entityId, updates.at(-1));
            revisions(linkedTaskId, tasks);
            const groups = changes.filter(g => g.entities.some(e => e.entityId === linkedTaskId));
            assert.equal(groups.length, updates.length);
            for (const group of groups) assert.ok(group.entities.some(e => e.entityId === row.entityId));
        }
        const duration = created('Read the tide recorder');
        const id = 'occ_' + createHash('sha256').update(JSON.stringify([accountId, duration.entityId, '0'])).digest('hex');
        const completed = history(id);
        assert.equal(completed.length, 1);
        const completedAt = completed[0].payload.completedAt;
        const last = localDay(completedAt, 1);
        const first = expected.get('R-linked').payload;
        assert.deepEqual(completed[0], {...duration, kind: 'task', entityId: id,
            payload: {...first, status: 'completed', completedAt}});
        expected.set(id, completed[0]);
        linked(duration, 'R-linked', 1, null, last, {...first.schedule, start: last + 'T09:00:00', due: last + 'T10:00:00'});
        assert.deepEqual(changes.find(g => g.entities.some(e => e.entityId === id)).entities.map(e => e.entityId).sort(),
            ['R-linked', id, duration.entityId].sort());
        if (variant === '--until') {
            assert.equal(rows.length, 5);
            return;
        }
        const finalStamp = history('R-count').at(-1).payload.completedAt;
        const start = localDay(finalStamp, 2);
        linked(created('Jetty lights'), 'R-count', 2, 2, null, {...expected.get('R-count').payload.schedule, start}, finalStamp);
        const weekly = created('Tide chart review');
        const {template} = weekly.payload;
        const originStart = '2027-01-01';
        assert.equal(template.projectId, account.inboxId);
        assert.deepEqual(template.schedule, {start: originStart, mode: 'allDay', timeZone: null, due: null});
        assert.deepEqual(weekly.payload, {projectId: account.inboxId, template, originStart, mode: 'allDay',
            timeZone: null, span: null, frequency: 'weekly', interval: 2, count: 4, nextIndex: 0, finished: false,
            cursorStart: originStart, pattern: {...base, anchor: 'scheduled', weekdays: [1, 5, 7], skipWeekends: true}});
        expected.set(weekly.entityId, weekly);
        assert.equal(rows.length, 12);
    }
    function checkPatterns() {
        const base = {anchor: 'scheduled', anchorZone: Intl.DateTimeFormat().resolvedOptions().timeZone, weekStart: 7,
            weekdays: [], monthDays: [], months: [], ordinal: null, workday: 'none', skipWeekends: false, until: null};
        const linkedTaskId = 'R-linked';
        const original = expected.get(linkedTaskId).payload;
        const dates = ['2027-01-29', '2027-02-26', '2027-03-01'];
        function created(title, frequency, start, selectors, linked = false) {
            const match = rows.filter(e => e.kind === 'series' && e.version === '1' && e.payload.template.title === title);
            assert.equal(match.length, 1, title);
            const row = match[0];
            const {template} = row.payload;
            assert.match(row.entityId, /^[\da-f-]{36}$/);
            assert.equal(template.projectId, account.inboxId);
            assert.deepEqual(template.schedule, {...original.schedule, start});
            assert.deepEqual(row.payload, {
                projectId: account.inboxId, template, originStart: start, mode: 'allDay', timeZone: null, span: null,
                frequency, interval: 1, pattern: {...base, ...selectors}, cursorStart: start,
                count: linked ? null : 4, nextIndex: 0, finished: false,
                ...(linked ? {linkedTaskId} : {})
            });
            return row;
        }
        function check(row, advances) {
            const updates = advances.map((fields, i) =>
                ({...row, version: String(i + 2), payload: {...row.payload, ...fields}}));
            assert.deepEqual(history(row.entityId), [row, ...updates]);
            expected.set(row.entityId, updates.at(-1) ?? row);
        }
        const day = (nextIndex, cursorStart) => ({nextIndex, cursorStart});
        if (variant === '--leap') {
            const row = created('Leap day maintenance', 'yearly', '2027-01-01', {months: [2], monthDays: [29]});
            check(row, [day(1, '2028-02-29')]);
            assert.equal(rows.length, 2);
            return;
        }
        const custom = created('Harbor calendar', 'custom', '2027-01-28', {dates}, true);
        const task = start => ({...original, schedule: {...original.schedule, start}});
        assert.deepEqual(custom.payload.template, task('2027-01-28'));
        check(custom, [{excludedIndexes: [2]}, {...day(1, dates[0]), excludedIndexes: [2]}, day(3, dates[2])]);
        revisions(linkedTaskId, [task('2027-01-28'), task(dates[0]), task(dates[2])]);
        const month = created('Month end inventory', 'monthly', '2027-01-31', {monthDays: [-1, 30, 31]});
        check(month, [day(1, '2027-02-28'), day(2, '2027-03-30')]);
        check(created('Fifth Monday audit', 'monthly', '2027-01-01', {ordinal: 5, weekdays: [1]}),
              [day(1, '2027-03-29')]);
        check(created('Last Friday checks', 'monthly', '2027-01-01', {ordinal: -1, weekdays: [5]}),
              [day(1, '2027-01-29')]);
        check(created('Leap day maintenance', 'yearly', '2028-02-29', {months: [2], monthDays: [29]}),
              [day(1, '2032-02-29')]);
        const id = 'occ_' + createHash('sha256').update(JSON.stringify([accountId, month.entityId, '1'])).digest('hex');
        const completed = history(id);
        assert.equal(completed.length, 1);
        const completedAt = completed[0].payload.completedAt;
        assert.match(completedAt, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/);
        const {template} = month.payload;
        assert.deepEqual(completed[0], {...month, kind: 'task', entityId: id,
            payload: {...template, status: 'completed', completedAt, schedule: {...template.schedule, start: '2027-02-28'}}});
        expected.set(id, completed[0]);
        assert.equal(rows.length, 17);
        for (const group of changes.filter(c => c.entities.some(e => e.entityId === linkedTaskId))) {
            assert.deepEqual(group.entities.map(e => e.entityId).sort(), [linkedTaskId, custom.entityId].sort());
        }
        assert.deepEqual(changes.at(-1).entities.map(e => e.entityId).sort(), [id, month.entityId].sort());
    }
    if (event) {
        const base = expected.get('E-harbor').payload;
        const date = offset => {
            const start = new Date(base.schedule.start + 'T00:00:00Z');
            start.setUTCDate(start.getUTCDate() + offset);
            return start.toISOString().slice(0, 10);
        };
        const fields = (title, index) => ({title, schedule: {...base.schedule, start: date(index)}, reminders: []});
        const archived = {...base, details: {...base.details, archivedIndexes: [1]}};
        const exception = {...base, details: {...base.details, exceptions: [
            {index: 1, fields: fields('Special harbor briefing', 1)}
        ]}};
        const split = {...exception, details: {...exception.details, segments: [
            {index: 2, fields: fields('Late harbor briefing', 2), rule: {...base.details.rule, count: 2}}
        ]}};
        const root = {...split, title: 'Opening harbor briefing'};
        const moved = {...base, details: {...base.details, exceptions: [{index: 1, fields: fields(base.title, 4)}]}};
        const stopped = {...moved, details: {...moved.details, segments: [{index: 2, fields: fields(base.title, 2), rule: null}]}};
        const removed = {...stopped, details: {...stopped.details, exceptions: [{index: 1, fields: null}]}};
        const updates = variant === '--event-drag' ? [moved, stopped, removed] : [archived, base, exception, split, root];
        assert.ok(changes.every(c => c.entities.length === 1 && c.entities[0].entityId === 'E-harbor'));
        revisions('E-harbor', updates.slice(0, groups[variant]));
    } else if (scope) checkScope();
    else if (anchors) checkAnchors();
    else if (patterns) checkPatterns();
    else {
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
    }
    assert.equal(current.entities.length, expected.size);
    for (const entity of current.entities) assert.deepEqual(entity, expected.get(entity.entityId));
    console.log('Verified %d change groups and %d full records.', changes.length, expected.size);
} finally {
    const closed = await fetch(origin + '/v1/sessions/current', {method: 'DELETE', headers, redirect: 'error'});
    assert.equal(closed.status, 204);
}
