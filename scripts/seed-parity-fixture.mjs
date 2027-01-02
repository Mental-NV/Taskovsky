// Run only against the disposable fixture from src/Server/tools/fixture.ps1.
// Never accept an existing account or follow a redirect to a different service.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const directory = process.argv[2];
const reservedMatrix = process.argv[3] === '--reserved-matrix';
const legacyMatrix = reservedMatrix || process.argv[3] === '--legacy-matrix';
const matrixCapture = process.argv[3] === '--matrix-capture';
const matrixOrder = process.argv[3] === '--matrix-order';
const matrixSwap = process.argv[3] === '--matrix-swap';
const matrixEditor = matrixSwap || process.argv[3] === '--matrix-editor';
const matrixTransfer = process.argv[3] === '--matrix-transfer';
const repeatPatterns = process.argv[3] === '--repeat-patterns';
const repeatAnchors = process.argv[3] === '--repeat-anchors';
const repeatScope = process.argv[3] === '--repeat-scope';
const overflowToday = process.argv[3] === '--calendar-overflow-today';
const calendarOverflow = overflowToday || process.argv[3] === '--calendar-overflow';
const calendarZones = process.argv[3] === '--calendar-zones';
const calendarDisplay = process.argv[3] === '--calendar-display';
const calendarActivity = calendarDisplay || process.argv[3] === '--calendar-activity';
const calendarLayers = calendarActivity || process.argv[3] === '--calendar-layers';
const ownedEvent = process.argv[3] === '--owned-event';
const repeatSkip = ownedEvent || repeatScope || repeatAnchors || repeatPatterns || process.argv[3] === '--repeat-skip';
const matrixBatch = process.argv[3] === '--matrix-batch';
const matrix = matrixBatch || matrixTransfer || matrixEditor || matrixOrder || matrixCapture || process.argv[3] === '--matrix';
const duplicate = process.argv[3] === '--duplicate';
const board = process.argv[3] === '--board';
const transfer = process.argv[3] === '--transfer';
const deleteFilter = process.argv[3] === '--delete-filter';
const scopedFilter = deleteFilter || process.argv[3] === '--scoped-filter';
const search = process.argv[3] === '--search';
const boardOptions = process.argv[3] === '--board-options';
const cardRanks = process.argv[3] === '--board-ranks';
const timelineSections = process.argv[3] === '--timeline-sections';
const timelineBlocks = process.argv[3] === '--timeline-blocks';
const timelineDisplay = timelineSections || timelineBlocks || process.argv[3] === '--timeline-display';
const layouts = timelineDisplay || process.argv[3] === '--layouts';
const display = process.argv[3] === '--display';
const completedPages = process.argv[3] === '--completed-pages';
const scopedOrder = process.argv[3] === '--scoped-order';
const pins = process.argv[3] === '--pins';
const inboxReplacement = process.argv[3] === '--inbox';
const tagPicker = process.argv[3] === '--tag-picker';
const tagMerge = process.argv[3] === '--tag-merge';
const tagRemoval = process.argv[3] === '--tag-removal';
const sectionNames = process.argv[3] === '--section-names';
const sectionTransfer = process.argv[3] === '--section-transfer';
const sectionRemoval = process.argv[3] === '--section-removal' || process.argv[3] === '--section-restore';
const smart = process.argv[3] === '--smart';
const listWriting = process.argv[3] === '--list-writing';
const taskLinks = process.argv[3] === '--task-links';
const writingActions = process.argv[3] === '--writing-actions';
const writingViews = process.argv[3] === '--writing-views';
const webWriting = process.argv[3] === '--web-writing';
const blockWriting = process.argv[3] === '--block-writing';
const inlineWriting = process.argv[3] === '--inline-writing';
const writing = webWriting || blockWriting || inlineWriting || writingViews || writingActions || taskLinks || listWriting || process.argv[3] === '--writing';
const datePilot = process.argv[3] === '--date-pilot';
const dates = process.argv[3] === '--dates';
const noteConversion = process.argv[3] === '--note-conversion';
const noteFilter = process.argv[3] === '--note-filter';
const batchPriority = process.argv[3] === '--batch-priority';
const batchDate = process.argv[3] === '--batch-date';
const batchShift = process.argv[3] === '--batch-shift';
const notes = batchShift || batchDate || batchPriority || noteFilter || noteConversion || process.argv[3] === '--notes';
const arrange = process.argv[3] === '--arrange';
const events = process.argv[3] === '--events';
const calendarPreferences = process.argv[3] === '--calendar-preferences';
const timelineTasks = calendarPreferences || events || arrange || process.argv[3] === '--timeline';
const futureTasks = process.argv[3] === '--future';
const linkedTasks = process.argv[3] === '--linked';
const sections = process.argv[3] === '--sections';
if (!directory || process.argv.length !== (duplicate || datePilot || writing || notes || calendarOverflow || calendarZones || calendarLayers || repeatSkip || matrix || legacyMatrix || board || transfer || sections || search || scopedFilter || smart || boardOptions || cardRanks || layouts || display || completedPages || scopedOrder || pins || inboxReplacement || tagPicker || tagMerge || tagRemoval || sectionNames || sectionTransfer || sectionRemoval || dates || linkedTasks || futureTasks || timelineTasks ? 4 : 3))
    throw Error('Supply a new private directory outside the repository for the disposable account.');
mkdirSync(directory, {mode: 0o700});
const save = (name, value) => writeFileSync(join(directory, name), JSON.stringify(value) + '\n', {mode: 0o600, flag: 'wx'});
const origin = 'http://127.0.0.1:55433';
const credentials = {email: randomUUID() + '@example.invalid', password: randomUUID()};
const deviceId = randomUUID();
let token;
async function request(path, body, expected = 200, method = body ? 'POST' : 'GET') {
    const response = await fetch(origin + path, {
        method, redirect: 'error',
        headers: {'Content-Type': 'application/json', ...(token && {Authorization: 'Bearer ' + token})},
        body: JSON.stringify(body)
    });
    assert.equal(response.status, expected, method + ' ' + path + ' returned ' + response.status);
    return response.json();
}

const account = await request('/v1/accounts', credentials, 201);
save('account.json', {...credentials, ...account, origin, deviceId});
const login = async id => {
    const session = await request('/v1/sessions', {...credentials, deviceId: id});
    assert.equal(session.account.accountId, account.accountId);
    return session.accessToken;
};
token = await login(deviceId);
const snapshot = version => request('/v' + version + '/me/snapshot');
if (legacyMatrix) {
    const before = await snapshot(1);
    const mutations = [5, 3, 1, 0].map((priority, rank) => ({
        kind: 'task', entityId: (reservedMatrix && rank === 0 ? 'occ_' : 'L-') + priority, operation: 'put', schemaVersion: 1, baseVersion: null,
        mutationId: randomUUID(), dependsOn: [], payload: {
            title: ['Check beacon', 'Confirm channel', 'Plot entry', 'Review tide chart'][rank],
            priority, status: 'open', lifecycle: 'active', projectId: account.inboxId, sortOrder: String(rank),
            completedAt: null, schedule: null, reminders: [], checklist: [], content: '> **Radio** [log](./log)\r\n'
        }
    }));
    const write = await request('/v1/me/sync', {cursor: before.cursor, deviceId, mutations});
    assert.deepEqual(write.results.map(r => r.status), mutations.map(() => 'accepted'));
    const page = await snapshot(1);
    assert.equal(page.entities.length, 5);
    save('v1.json', page);
    console.log('Verified v1 Matrix fixture before explicit upgrade.');
    process.exit(0);
}
for (const version of [1, 2, 3]) {
    if (version > 1) assert.equal((await request('/v' + version + '/me/upgrade', {})).schemaVersion, version);
    const page = await snapshot(version);
    assert.equal(page.entities.find(e => e.payload.isInbox).entityId, account.inboxId);
    save('v' + version + '.json', page);
}
const digest = input => createHash('sha256').update(input).digest('hex');
const bytes = Buffer.alloc(262144 + 37, 0x41);
const sha256 = digest(bytes);
if (!datePilot && !writing && !notes && !calendarOverflow && !calendarLayers && !repeatSkip && !matrix && !boardOptions && !cardRanks && !layouts && !display && !completedPages && !scopedOrder && !pins && !inboxReplacement && !tagPicker && !tagMerge && !tagRemoval && !sectionNames && !sectionTransfer && !sectionRemoval) for (const index of [0, 1]) {
    const data = bytes.subarray(index * 262144, (index + 1) * 262144).toString('base64');
    const chunk = await request('/v3/me/files/' + sha256 + '/chunks/' + index, {data, byteLength: bytes.length}, 200, 'PUT');
    assert.equal(chunk.ready, index === 1);
}

const day = '2026-03-02', timeZone = 'America/New_York', stamp = day + 'T14:00:00Z';
const allDay = {mode: 'allDay', timeZone: null, start: day, due: null};
const named = (name, order = 0) => ({name, sortOrder: String(order)});
const put = (kind, entityId, payload, baseVersion = null) => ({
    kind, entityId, payload, baseVersion, schemaVersion: 3, operation: 'put', dependsOn: [], mutationId: randomUUID()
});
function list(id, name, rank, fields = {}) {
    return put('project', id, {...named(name, rank), isInbox: false, color: null, archived: false, groupId: null,
        listType: 'mixed', layout: 'list', emoji: '', showInSmartLists: true, pinned: false, ...fields});
}
function task(id, title, rank, fields = {}) {
    return put('task', id, {
        projectId: account.inboxId, title, content: '', priority: 0, status: 'open', lifecycle: 'active',
        sortOrder: String(rank), schedule: null, completedAt: null, checklist: [], reminders: [], columnId: null,
        parentId: null, cardOrder: String(rank), siblingOrder: String(rank), tagIds: [], itemType: 'task',
        pinned: false, progress: 0, ...fields
    });
}
const tree = {projectId: 'A-board', columnId: 'A-column'};
const root = task('A-root', 'Field notes', '9007199254740993', {
    ...tree, priority: 3, tagIds: ['A-childTag'], focusEstimate: {unit: 'pomo', value: 3},
    content: '**Съёмка** 🌲 e\u0301\r\n\r\n' + '> [Field log](./log) ~~draft~~\r\n'.repeat(48),
    checklist: [true, false].map((completed, i) => ({
        id: 'step-' + i, title: ['Pack', 'Check lens'][i], completed, sortOrder: String(i)
    }))
});
const timer = put('timer', 'A-clock', {...named('Night shift'), mode: 'focus', durationSeconds: 1500, taskId: 'A-root',
    phase: 'ready', runId: null, startedAt: null, changedAt: null, elapsedSeconds: 0});
const closed = ['completed', 'abandoned', 'trash'].map((s, i) => task('A-' + s, s, i + 10));
const archive = list('A-archive', 'Previous seasons', 4);
const linked = task('A-journal', 'Evening review', 8);
const changes = [
    linked,
    put('listGroup', 'A-folder', named('Field trips')),
    list('A-board', 'Observations', 1, {color: '#4772FA', layout: 'board', groupId: 'A-folder'}),
    // Branch transfer and outdent need the hierarchical List destination.
    list('A-line', 'Expeditions', 2, {color: '#169872', layout: transfer ? 'list' : 'timeline', groupId: 'A-folder'}),
    list('A-empty', 'Someday', 3), archive, list('A-hidden', 'Private', 5, {showInSmartLists: false}),
    put('tag', 'A-tag', named('Travel')), put('tag', 'A-childTag', {...named('Spring'), parentTagId: 'A-tag'}),
    put('column', 'A-column', {...named('In progress'), projectId: 'A-board'}),
    root, task('A-note', root.payload.title, 2, {...tree, itemType: 'note', content: 'Keep **Markdown** intact.'}),
    ...[1, 2, 3, 4].map(i => task('A-level' + i, 'Level ' + (i + 1), i,
        {...tree, parentId: i === 1 ? 'A-root' : 'A-level' + (i - 1)})),
    task('A-Inbox', 'Survey route', -1),
    task('A-range', 'Site visit', 1, {projectId: 'A-line', schedule: {...allDay, due: '2026-03-04'}}),
    task('A-due', 'Return camera', 2, {schedule: {...allDay, start: null, due: day}}),
    ...['00', '30'].map((mm, i) => task('A-slot' + i, 'Inspection ' + (i + 1), i + 3, {
        projectId: 'A-line', schedule: {mode: 'instant', timeZone, start: day + 'T14:' + mm + ':00Z', due: day + 'T15:' + mm + ':00Z'}
    })),
    ...closed,
    put('savedFilter', 'A-filter', {...named('On site'), match: 'all', conditions: [{tagId: 'A-childTag'}], editorMode: 'normal'}),
    put('viewSort', digest('project/A-board'), {view: 'project', targetId: 'A-board', orderBy: 'manual',
        direction: 'ascending', groupBy: 'none', manualOrder: ['A-root', 'A-note']}),
    put('preference', 'weekStart', {key: 'weekStart', value: timelineTasks ? 'sunday' : 'monday'}),
    put('taskTemplate', 'A-template', {...named('Photography'), title: 'Prepare camera', content: '**Tripod**',
        priority: 0, schedule: null, reminders: [], checklist: [], details: {itemType: 'task', tagNames: ['Spring'],
            children: [{parentIndex: 0, itemType: 'task', title: 'Charge', content: '', checklist: [], tagNames: []}]}}),
    put('series', 'A-daily', {projectId: account.inboxId, template: task('template', 'Daily journal', 6, {schedule: allDay}).payload,
        originStart: day, mode: 'allDay', timeZone: null, span: null, frequency: 'daily', interval: 1, count: 5, nextIndex: 0, finished: false}),
    put('event', 'A-lesson', {title: 'Photography', sortOrder: '0', schedule: allDay, reminders: [],
        details: {rule: {frequency: 'daily', interval: 1, count: 5}, archived: false, segments: [], exceptions: [],
            course: {name: 'Spring term', color: '#4772FA', lessons: [{weekday: 1, weeks: [1, 3], firstLesson: 2,
                lastLesson: 3, teacher: 'Alex', room: 'Studio'}]}}}),
    put('comment', 'A-comment', {sortOrder: '0', taskId: 'A-root', body: 'Light at dawn', createdAt: stamp, editedAt: stamp}),
    put('attachment', 'A-file', {taskId: 'A-root', commentId: 'A-comment', fileName: 'field.bin', sha256,
        byteLength: bytes.length, previewSize: 'medium', sortOrder: '0'}),
    put('matrixSettings', 'matrix', {showCompleted: false, quadrants: [5, 3, 1, 0].map((p, i) =>
        ({level: i + 1, name: '', emoji: '', priority: [p], dates: [], sort: 'date', manualOrder: []}))}),
    put('habit', 'A-water', {...named('Water'), goal: '1.75', timeZone, weekdays: [1, 2, 3, 4, 5, 6, 7],
        details: {icon: 'habit_drink_water', sectionId: null, archived: false, frequency: 'weeklyCount', timesPerWeek: 3,
            startDate: day, endDate: null, targetDays: 21, measure: 'quantity', unit: 'litres', entry: 'step',
            step: '0.25', logEnabled: true, encouragement: 'Drink water', reminders: []}}),
    put('checkIn', digest('A-water/' + day), {habitId: 'A-water', date: day, value: '0.75', goal: '1.75',
        details: {unit: 'litres', log: 'Morning', state: 'recorded'}}),
    put('countdown', 'A-count', {...named('Birthday'), mode: 'date', target: '2000-03-05', timeZone,
        details: {type: 'birthday', icon: '🎂', archived: false, direction: 'down', dayOne: false, ignoreYear: false,
            showAge: true, frequency: 'yearly', interval: 1, showInSmartLists: true, smartWindow: 'threeDays',
            reminders: [{id: 'A-birthday', daysBefore: 3, time: '09:00'}], remark: 'Dinner'}}),
    timer,
    put('focusRecord', 'A-history', {origin: 'manual', timerId: null, title: 'Night shift', taskId: 'A-root',
        startedAt: '2026-03-03T04:59:00Z', endedAt: '2026-03-03T05:01:00Z', elapsedSeconds: 120})
];

let cursor = (await snapshot(3)).cursor;
async function submit(mutations, invalid = false) {
    const page = await request('/v3/me/sync', {cursor, deviceId, mutations});
    assert.equal(page.results.length, mutations.length);
    const failures = page.results.flatMap((result, i) => {
        assert.equal(result.mutationId, mutations[i].mutationId);
        const outcome = result.error?.code ?? result.status;
        return outcome === (invalid ? 'invalid_payload' : 'accepted') ? [] : [[mutations[i].entityId, outcome]];
    });
    assert.deepEqual(failures, []);
    cursor = page.nextCursor;
    return page;
}
if (datePilot || writing) {
    const marker = 'TXQ' + randomUUID().slice(0, 8).toUpperCase();
    const rows = webWriting || blockWriting || inlineWriting ? [
        task('W-log', webWriting || blockWriting ? 'Harbor observations' : 'Salinity log', 0,
            {itemType: 'note', content: webWriting ? '> Watch the gauge\r\n\r\n```\r\npressure = 42\r\n```\r\n\r\n---\r\n\r\nTide log' :
                blockWriting ? 'Watch the gauge' : 'Salinity signal'}),
        task('W-range', webWriting ? 'Tide web link' : blockWriting ? 'Harbor observations' : 'Range highlight', 1,
            {itemType: 'note', content: webWriting ? 'Tide log' :
                blockWriting ? 'Before the test\n\n```\npressure = 42\n```\n\nAfter the test' : '::Salinity signal::'}),
        task('W-control', 'Sample bottles', 2, {priority: 5, progress: 40, content: 'Gauge 🚲\r\nTide э\u0301'}),
        task('W-locked', 'Source markers', 3, {itemType: 'note', content: '<pre>e\u0301</pre>\r\n~~~'}),
        task('W-trash', 'Mooring trash', 4),
        list('W-archive', 'Old buoys', 1),
        task('W-hidden', 'Mooring archived', 5, {projectId: 'W-archive'})
    ] : writingViews ? [
        task('W-log', 'Logbook reference', 0, {itemType: 'note', content: 'Retain the opening\nReplace this line'}),
        task('W-tide', 'Tidal observations', 1, {itemType: 'note', content: ['- [ ] Opening entry',
            ...Array.from({length: 64}, (_, i) => 'Tide reading ' + String(i + 1).padStart(2, '0')),
            '- [x] Final entry'].join('\n')}),
        task('W-other', 'Gauge reading', 2, {priority: 5, progress: 40, content: 'Gauge 🚲\r\nTide э\u0301'}),
        task('W-locked', 'Source markers', 3, {itemType: 'note', content: '<pre>e\u0301</pre>\r\n~~~'}),
        task('W-trash', 'Mooring trash', 4),
        list('W-archive', 'Old buoys', 1),
        task('W-hidden', 'Mooring archived', 5, {projectId: 'W-archive'}),
        list('W-board', 'Review', 2, {layout: 'board'}),
        task('W-card', 'Review depth', 6, {projectId: 'W-board'})
    ] : writingActions ? [
        task('W-log', 'Inspect the tide chart', 0, {itemType: 'note', content: 'An incorect reading'}),
        task('W-spell', 'Reading spellings', 1, {content: 'An incorect reading', progress: 40, priority: 5}),
        task('W-styled', 'Tide notes', 2, {itemType: 'note', content: '**wind** e\u0301\r\nAn incorect reading'})
    ] : taskLinks ? [
        task('W-links', 'Harbor link notes', 0, {itemType: 'note'}),
        task('W-lead', 'Mooring alpha', 1),
        task('W-beacon', 'Mooring beta', 2, {priority: 5, progress: 40}),
        task('W-complete', 'Mooring completed', 3),
        task('W-trash', 'Mooring trash', 4),
        list('W-archive', 'Old buoys', 1),
        task('W-hidden', 'Mooring archived', 5, {projectId: 'W-archive'}),
        list('W-bay', 'Bay', 2),
        task('W-survey', 'Survey', 6, {projectId: 'W-bay'}),
        task('W-radio', 'Radio', 7, {projectId: 'W-bay', parentId: 'W-survey'})
    ] : listWriting ? [
        task('W-survey', 'Survey checklist', 0, {itemType: 'note',
            content: 'Check both posts\n- [x] Inspect the mooring\n- [ ] Check the tide'}),
        task('W-log', 'Salinity log', 1, {itemType: 'note', content: 'Salinity signal'}),
        task('W-source', 'Observations', 2, {itemType: 'note', content: 'Gauge 🚲\nTide э\u0301'}),
        task('W-control', 'Sample bottles', 3, {progress: 40, priority: 5,
            checklist: [{id: 'W-step', title: 'Label each', completed: false, sortOrder: '0'}]})
    ] : writing ? [task('W-log', 'Taskovsky QA Juniper ' + marker, 0)] : [task('harbor-birch', 'QA Harbor Birch ' + marker, 0),
        task('harbor-cedar', 'QA Harbor Cedar ' + marker, 1)];
    await submit(rows);
    if (webWriting || blockWriting || inlineWriting || taskLinks || writingViews) {
        const update = (id, fields) => {
            const row = rows.find(r => r.entityId === id);
            Object.assign(row.payload, fields);
            return put(row.kind, id, row.payload, '1');
        };
        await submit([...(taskLinks ? [update('W-complete', {status: 'completed', completedAt: stamp})] : []),
            update('W-trash', {lifecycle: 'trash'}), update('W-archive', {archived: true})]);
    }
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows)
        assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId)?.payload, row.payload);
    save('populated.json', fresh);
    if (webWriting) console.log('Verified Tide web link, combined blocks and protected controls');
    else if (blockWriting) console.log('Verified quote input, fenced example and protected controls');
    else if (inlineWriting) console.log('Verified inline sources, highlighted range and protected controls');
    else if (writingViews) console.log('Verified Logbook, long note, protected source and window controls');
    else if (writingActions) console.log('Verified note, spelling task and styled Unicode source');
    else if (taskLinks) console.log('Verified link source, current and hidden destinations');
    else if (listWriting) console.log('Verified writing selection and Unicode fixture');
    else console.log('Verified %d undated Inbox items with marker %s', rows.length, marker);
    process.exit(0);
}
if (batchShift) {
    const zone = 'America/New_York';
    const timed = (start, due, timeZone = zone) => ({mode: 'instant', timeZone, start, due});
    const schedule = timed('2026-11-29T15:00:00Z', '2026-11-29T16:00:00Z');
    const occurrence = digest(['instant', zone, schedule.start, schedule.due, 'start', '-15'].join('\n'));
    const projectId = 'W-inspect';
    const rows = [
        list(projectId, 'Inspection log', 1, {listType: 'task'}),
        task('W-check', 'Berth check', 0, {projectId, schedule: timed('2026-11-29T16:00:00Z', '2026-11-29T17:00:00Z')}),
        task('W-change', 'Berth change', 10, {projectId, schedule, priority: 3, content: '> **Unchanged** [log](./log) ⚓ e\u0301\r\n',
            reminders: [{id: 'ring', anchor: 'start', offsetMinutes: -15, snooze: {occurrence, fireAt: null}}]}),
        task('W-east', 'East pier call', 0, {schedule: timed('2026-03-08T14:00:00Z', '2026-03-08T14:45:00Z')}),
        task('W-west', 'West pier call', 10, {schedule: timed('2026-03-08T14:00:00Z', null, 'Europe/London')}),
        task('W-limit', 'Calendar limit', 20, {schedule: {mode: 'allDay', timeZone: null, start: '9999-12-30', due: '9999-12-31'}}),
        task('W-empty', 'Keep without date', 30)
    ];
    await submit(rows);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows)
        assert.deepEqual(fresh.entities.find(e => e.kind === row.kind && e.entityId === row.entityId)?.payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified New York pair, mixed zones, calendar limit and undated peer.');
    process.exit(0);
}
if (batchPriority || batchDate) {
    const projectId = batchDate ? account.inboxId : 'B-watch';
    const rows = batchDate ? [
        task('B-channel', 'QA8DF7 Buoy', 1, {projectId, progress: 45,
            content: '> **Keep** [channel](./log) 🌊 e\u0301\r\n'}),
        task('B-calls', 'QA8DF7 Horn', 2, {projectId, itemType: 'note', content: '# Preserve me'})
    ] : [
        list(projectId, 'Watch register', 1),
        task('B-tide', 'A. Read the tide tables', 1, {projectId}),
        task('B-channel', 'B. Check the channel', 2, {projectId, progress: 45,
            content: '> **Keep** [channel](./log) 🌊 e\u0301\r\n'}),
        task('B-calls', 'C. Record the call signs', 3, {projectId, itemType: 'note', content: '# Preserve me'}),
        task('B-log', 'D. Confirm the logbook', 4, {projectId})
    ];
    rows.push(task('B-done', 'E. Keep the report', 5, {projectId, priority: 5, schedule: allDay,
            reminders: [{id: 'B-start', anchor: 'start', offsetMinutes: -15}]}));
    await submit(rows);
    const done = rows.at(-1);
    done.payload = {...done.payload, status: 'completed', completedAt: stamp};
    await submit([put('task', done.entityId, done.payload, '1')]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows)
        assert.deepEqual(fresh.entities.find(e => e.kind === row.kind && e.entityId === row.entityId)?.payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified mixed selection fixture and closed task.');
    process.exit(0);
}
if (notes) {
    const archive = list('N-archive', 'Old log', 4);
    const rows = [
        list('N-source', 'Dock notebook', 1, {listType: 'note'}),
        list('N-mixed', 'Harbor reference', 2),
        list('N-other', 'Stores', 3, {listType: 'task'}), archive,
        put('column', 'N-berth', {...named('Berth'), projectId: 'N-mixed'}),
        put('column', 'N-foreign', {...named('Berth'), projectId: 'N-other'}),
        task('N-protected', 'Depth log', 1, {projectId: 'N-source', itemType: 'note',
            content: '> **Keep** [tides](./tides) 🌊 e\u0301\r\n', schedule: allDay,
            reminders: [{id: 'N-alarm', anchor: 'start', offsetMinutes: -30}]}),
        task('N-station', 'Station names', 2, {projectId: 'N-mixed', itemType: 'note', columnId: 'N-berth'}),
        task('N-radio', noteFilter ? 'Station names' : 'Radio checks', 3, {projectId: 'N-mixed', columnId: 'N-berth', priority: 5, progress: 25})
    ];
    if (noteConversion) {
        const projectId = 'N-mixed';
        const endpoint = {mode: 'instant', timeZone: 'America/New_York', start: stamp, due: '2026-03-03T15:00:00Z'};
        rows.push(
            task('N-done', 'Water samples', 0, {projectId, pinned: true, priority: 5, progress: 80,
                focusEstimate: {unit: 'pomo', value: 3},
                content: '> **Survey** [tides](./tides) 🌊 e\u0301', schedule: endpoint,
                reminders: [{id: 'N-start', anchor: 'start', offsetMinutes: -15},
                    {id: 'N-end', anchor: 'due', offsetMinutes: -5}],
                checklist: [{id: 'N-log', title: 'Log results', completed: true, sortOrder: '10', schedule: allDay},
                    {id: 'N-fill', title: 'Fill vial', completed: false, sortOrder: '2', schedule: {...endpoint, due: null}}]}),
            task('N-due', 'Collect sample', 1, {projectId, schedule: {...allDay, start: null, due: day},
                reminders: [{id: 'N-due-alarm', anchor: 'due', offsetMinutes: 0}]}),
            task('N-parent', 'Route', 4, {projectId}),
            task('N-leaf', 'Buoy', 5, {projectId, parentId: 'N-parent'}),
            task('N-old', 'Archive', 1, {projectId: 'N-archive'})
        );
    }
    await submit(rows);
    if (noteConversion) {
        // The initial put must be active/open. Close only after creation.
        const done = rows.find(row => row.entityId === 'N-done');
        done.payload = {...done.payload, status: 'completed', completedAt: stamp};
        await submit([put('task', done.entityId, done.payload, '1')]);
    }
    archive.payload.archived = true;
    await submit([put('project', archive.entityId, archive.payload, '1')]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows)
        assert.deepEqual(fresh.entities.find(e => e.kind === row.kind && e.entityId === row.entityId)?.payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified note, mixed and task lists with a protected note and distinct section owners.');
    process.exit(0);
}
if (calendarOverflow) {
    const now = new Date();
    const start = overflowToday ? [now.getFullYear(), now.getMonth() + 1, now.getDate()]
        .map(n => String(n).padStart(2, '0')).join('-') : '2026-11-29';
    const rows = Array.from({length: 12}, (_, i) => put('event', 'M-event-' + i, {
        title: i < 2 ? 'Daily briefing' : 'Harbor check ' + i, sortOrder: String(i),
        schedule: {...allDay, start}, reminders: []
    }));
    rows.push(list('M-log', 'Inspection log', 1, {color: '#4772FA', listType: 'task'}));
    await submit(rows);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows) assert.deepEqual(fresh.entities.find(e => e.kind === row.kind && e.entityId === row.entityId)?.payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified twelve Calendar events on ' + start + ' with two same-title IDs.');
    process.exit(0);
}
if (calendarLayers) {
    const now = new Date(), earlier = new Date(now);
    earlier.setDate(earlier.getDate() - 1);
    const civil = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(n => String(n).padStart(2, '0')).join('-');
    const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone;
    const target = calendarActivity ? civil(now) : '2026-11-29';
    const light = {...named('Harbor light test', calendarActivity ? 0 : 1), mode: 'date', timeZone, target,
        details: {type: 'countdown', icon: '', archived: false, direction: 'down', dayOne: false, ignoreYear: false,
            showAge: false, frequency: 'none', interval: 1, showInSmartLists: false, smartWindow: 'day', reminders: [], remark: ''}};
    const rows = [put('countdown', 'C-lamp', light)];
    if (calendarActivity) {
        const date = civil(earlier), name = 'Check the harbor lamp';
        const stamp = seconds => new Date(now.getTime() - seconds * 1000).toISOString().slice(0, 19) + 'Z';
        rows.push(put('habit', 'C-lamp', {...named(name), goal: 1, timeZone, weekdays: [1, 2, 3, 4, 5, 6, 7],
            details: {icon: 'habit_daily_check_in', archived: false, sectionId: null, frequency: 'daily', timesPerWeek: 1,
                startDate: date, endDate: null, targetDays: null, measure: 'boolean', unit: 'count', entry: 'full', step: 1,
                logEnabled: false, encouragement: '', reminders: ['08:35']}}),
            put('checkIn', digest('C-lamp/' + date), {habitId: 'C-lamp', date, goal: 1, value: 1}),
            put('focusRecord', 'C-lamp', {origin: 'manual', timerId: null, focusType: 'pomo', title: name,
                taskId: null, habitId: 'C-lamp', startedAt: stamp(120), endedAt: stamp(60), elapsedSeconds: 60, note: ''}));
    } else {
        rows.push(task('C-lamp', 'Check the desk', 0, {schedule: {...allDay, start: target}}),
            put('countdown', 'C-archived', {...light, name: 'Old lamp', details: {...light.details, archived: true}}));
    }
    if (calendarDisplay) {
        const at = weekday => civil(new Date(now.getFullYear(), now.getMonth(), now.getDate() - now.getDay() + weekday));
        const day = weekday => ({...allDay, start: at(weekday)});
        const harbor = {projectId: 'C-harbor', schedule: day(4)};
        const step = {id: 'C-tide', title: 'Check the tide recorder', completed: false, sortOrder: '0', schedule: day(5)};
        const template = task('unused', 'Morning gauge test', 8, harbor).payload;
        rows.push(list('C-harbor', 'Harbor inspections', 0, {color: '#FF7070', listType: 'task'}),
            list('C-pilot', 'Pilot notes', 1, {color: '#4772FA', listType: 'task'}),
            put('tag', 'C-clear', named('Sky')),
            put('tag', 'C-mist', {...named('Mist', 1), color: '#349872'}),
            put('tag', 'C-fog', {...named('Fog', 2), color: '#E13E39'}),
            task('C-parent', 'Verify the forecast', 0, {...harbor, priority: 5, tagIds: ['C-clear', 'C-mist', 'C-fog'],
                content: '**Log**\r\n==潮== [chart](./chart) e\u0301', checklist: [step]}),
            task('C-child', 'Call the watch keeper', 1, {...harbor, parentId: 'C-parent'}),
            task('C-done', 'Read the previous forecast', 2, harbor),
            task('C-notes', 'Update the pilot notes', 3, {projectId: 'C-pilot', schedule: day(5)}),
            task('C-page', 'Coastal navigation and weather notes from the harbor master', 4, {itemType: 'note', schedule: day(3)}),
            task('C-log', 'Undated tide log', 5, {checklist: [
                {...step, title: 'Read the gauge', schedule: day(1)},
                {...step, id: 'C-closed', completed: true, sortOrder: '1', schedule: day(2)},
                {id: 'C-blank', title: 'Review the log', sortOrder: '2', completed: false}]}),
            put('event', 'C-weekend', {title: 'Weekend briefing', sortOrder: '0', schedule: day(0), reminders: []}),
            put('event', 'C-course', {title: 'Tides', sortOrder: '1', reminders: [],
                schedule: {mode: 'floating', start: at(3) + 'T13:00:00', due: at(3) + 'T13:45:00', timeZone: null},
                details: {archived: false, rule: null, segments: [], exceptions: [], course: {
                    name: 'Winter timetable', color: '#4772FA', lessons: [
                        {weekday: 3, weeks: [1, 2], firstLesson: 2, lastLesson: 3, room: 'Chart room', teacher: 'Alex Marin'}]}}}),
            put('series', 'C-gauge', {projectId: harbor.projectId, template, mode: 'allDay', timeZone: null,
                originStart: at(4), span: null, frequency: 'daily', interval: 1, count: 2, nextIndex: 0, finished: false}));
    }
    await submit(rows);
    if (calendarDisplay) {
        const previous = rows.find(row => row.entityId === 'C-done');
        previous.payload = {...previous.payload, status: 'completed', completedAt: now.toISOString().slice(0, 19) + 'Z'};
        await submit([put('task', previous.entityId, previous.payload, '1')]);
    }
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows) assert.deepEqual(fresh.entities.find(e => e.kind === row.kind && e.entityId === row.entityId)?.payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified Calendar overlay fixture on ' + target + ' with scoped identities.');
    process.exit(0);
}
if (ownedEvent) {
    const now = new Date();
    const start = [now.getFullYear(), now.getMonth() + 1, now.getDate()].map(n => String(n).padStart(2, '0')).join('-');
    const meeting = {title: 'Local harbor briefing', sortOrder: '0', reminders: [], schedule: {...allDay, start},
        details: {archived: false, rule: {frequency: 'daily', interval: 1, count: 4}, segments: [], exceptions: []}};
    await submit([put('event', 'E-harbor', meeting), list('E-log', 'Inspection log', 1, {listType: 'task'}),
        put('preference', 'desktopFeatures', {key: 'desktopFeatures', value: {rail: ['focus', 'countdown']}})]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, 4);
    assert.deepEqual(fresh.entities.find(e => e.entityId === 'E-harbor').payload, meeting);
    save('populated.json', fresh);
    console.log('Verified owned event with four dates starting on ' + start + ' and unrelated list and preference.');
    process.exit(0);
}
if (repeatSkip) {
    const schedule = {...allDay, start: '2027-01-28'};
    const pattern = {anchor: 'scheduled', anchorZone: 'America/New_York', weekStart: 1,
        weekdays: [], monthDays: [], months: [], ordinal: null, workday: 'last', skipWeekends: false, until: null};
    const item = task('R-linked', 'B. Linked watch', '9007199254740993', {
        schedule, content: '**Logs**\r\n==潮== [ship](./ship) e\u0301', priority: 3, progress: 20,
        reminders: [{id: 'R-alarm', anchor: 'start', offsetMinutes: -5}]
    });
    if (repeatScope) {
        const day = '2026-11-29';
        const template = task('template', 'Inspect ferry mooring', 2, {schedule: {...allDay, start: day}}).payload;
        const series = {projectId: account.inboxId, template, mode: 'allDay', timeZone: null, originStart: day,
            span: null, frequency: 'daily', interval: 1, count: 4, nextIndex: 0, finished: false};
        item.payload.title = 'Inspect dock lights';
        item.payload.schedule = {mode: 'floating', start: day + 'T09:00:00', due: day + 'T10:00:00', timeZone: null};
        await submit([put('series', 'R-ferry', series), item, task('R-control', 'Weather radio', 4)]);
        await submit([{...put('task', item.entityId, {seriesId: 'R-watch', series: {...series, linkedTaskId: item.entityId,
            template: item.payload, mode: 'floating', originStart: item.payload.schedule.start, span: 3600, count: 8}}, '1'),
            operation: 'startTaskRepeat'}]);
        await submit([{...put('series', 'R-watch', {occurrenceKey: '0', completedAt: '2026-11-29T07:00:00Z'}, '1'),
            operation: 'completeOccurrence'}]);
        await submit([{...put('series', 'R-watch', {occurrenceKey: '3', skippedAt: '2026-11-29T08:00:00Z'}, '2'),
            operation: 'skipOccurrence'}]);
        token = await login(randomUUID());
        const fresh = await snapshot(3);
        assert.equal(fresh.entities.length, 6);
        assert.deepEqual(fresh.entities.find(e => e.entityId === 'R-ferry').payload, series);
        const linked = fresh.entities.find(e => e.entityId === 'R-watch').payload;
        assert.equal(linked.nextIndex, 1);
        assert.deepEqual(linked.excludedIndexes, [3]);
        assert.equal(fresh.entities.filter(e => e.payload.status === 'completed').length, 1);
        save('populated.json', fresh);
        console.log('Verified the four-day series, linked duration, completed history, skipped index and unrelated control.');
        process.exit(0);
    }
    if (repeatAnchors) {
        const today = new Date();
        today.setDate(today.getDate() - 2);
        const start = [today.getFullYear(), today.getMonth() + 1, today.getDate()].map(n => String(n).padStart(2, '0')).join('-');
        item.payload.title = 'Read the tide recorder';
        item.payload.schedule = {mode: 'floating', start: start + 'T09:00:00', due: start + 'T10:00:00', timeZone: null};
        const check = task('R-count', 'Jetty lights', 7, {schedule: {...allDay, start}});
        await submit([item, check, task('R-control', 'Weather radio', 4)]);
        token = await login(randomUUID());
        const fresh = await snapshot(3);
        assert.equal(fresh.entities.length, 4);
        for (const row of [item, check]) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
        save('populated.json', fresh);
        console.log('Verified the floating one-hour task, dated task and unrelated control.');
        process.exit(0);
    }
    if (repeatPatterns) {
        item.payload.title = 'Harbor calendar';
        item.payload.schedule = {...schedule, start: '2027-01-27'};
        await submit([item, task('R-control', 'Weather radio', 4)]);
        token = await login(randomUUID());
        const fresh = await snapshot(3);
        assert.equal(fresh.entities.length, 3);
        assert.deepEqual(fresh.entities.find(e => e.entityId === item.entityId).payload, item.payload);
        save('populated.json', fresh);
        console.log('Verified the dated task, preserved Markdown and unrelated control.');
        process.exit(0);
    }
    const series = {projectId: account.inboxId, template: {...item.payload, title: 'A. Last workday harbor audit'},
        originStart: schedule.start, mode: 'allDay', timeZone: null, span: null, frequency: 'monthly', interval: 1,
        pattern, cursorStart: schedule.start, count: 3, nextIndex: 0, finished: false};
    const rows = [put('series', 'R-harbor', series), item, task('R-control', 'C. Weather radio', 4)];
    await submit(rows);
    await submit([{...put('task', item.entityId, {seriesId: 'R-watch',
        series: {...series, linkedTaskId: item.entityId, template: item.payload, count: 2}}, '1'), operation: 'startTaskRepeat'}]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, 5);
    assert.deepEqual(fresh.entities.find(e => e.entityId === 'R-harbor').payload, series);
    assert.deepEqual(fresh.entities.find(e => e.entityId === 'R-linked').payload, item.payload);
    assert.equal(fresh.entities.find(e => e.entityId === 'R-watch').payload.linkedTaskId, item.entityId);
    save('populated.json', fresh);
    console.log('Verified generated and linked workday series and unrelated control.');
    process.exit(0);
}

if (matrixBatch) {
    const quadrants = [
        {level: 1, priority: [5], dates: []}, {level: 2, priority: [], dates: ['today']},
        {level: 3, priority: [1], dates: []}, {level: 4, priority: [], dates: ['undated']}
    ].map(q => ({...q, name: '', emoji: '', sort: 'title', manualOrder: []}));
    const rows = [
        task('D-logs', 'A. Check the operating logs', '9007199254740993',
            {content: '> **First** [record](./log) e\u0301\r\n', progress: 25}),
        task('D-radio', 'B. Radio terminology', 2, {itemType: 'note', content: '~~Call~~\r\n==Deck==\n'}),
        put('matrixSettings', 'matrix', {showCompleted: true, quadrants})
    ];
    await submit(rows);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified mixed Matrix task, note and four rules.');
    process.exit(0);
}
if (matrixTransfer) {
    const quadrants = [5, 3, 1, 0].map((p, i) => ({
        level: i + 1, name: '', emoji: '', priority: [p], dates: [], sort: i ? 'date' : 'manual', manualOrder: []
    }));
    const rows = [
        put('listGroup', 'B-folder', named('Dockyard')),
        put('tag', 'B-tide', named('Tide log')),
        put('tag', 'B-merged', named('Port log', 1)),
        put('tag', 'B-extra', named('Inventory', 2)),
        list('B-list', 'Inspections', 2, {showInSmartLists: false, groupId: 'B-folder'}),
        task('B-ladder', 'Check pilot ladder', '9007199254740993', {
            content: '> **Check** [original](./log) e\u0301\r\n', progress: 25, focusEstimate: {unit: 'pomo', value: 2}
        }),
        task('B-rungs', 'Inspect rungs', 2, {parentId: 'B-ladder', tagIds: ['B-extra']}),
        task('B-serial', 'Photograph serial number', 3, {parentId: 'B-rungs', priority: 3}),
        task('B-note', 'Bridge note', 4, {itemType: 'note', projectId: 'B-list', tagIds: ['B-tide']}),
        put('matrixSettings', 'matrix', {showCompleted: true, quadrants})
    ];
    await submit(rows);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, rows.length + 1);
    for (const row of rows) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified folded branch seed, three tags, hidden list, note and manual destination.');
    process.exit(0);
}
if (matrixEditor) {
    const rows = [
        put('listGroup', 'Q-folder', named('Harbor')),
        list('Q-list', 'Dock rounds', 1, {showInSmartLists: false, groupId: 'Q-folder'}),
        put('tag', 'Q-tag', named('Waterfront')),
        task('Q-desk', 'Check the desk', 1, {content: '> **Log** [original](./log) e\u0301\r\n'}),
        task('Q-call', 'Call harbor control', 2),
        task('Q-dock', 'Inspect the dock', 3, {projectId: 'Q-list', tagIds: ['Q-tag']})
    ];
    await submit(rows);
    const call = rows[4];
    call.payload.status = 'completed';
    call.payload.completedAt = stamp;
    const quadrants = [5, 3, 1, 0].map((p, i) =>
        ({level: i + 1, name: '', emoji: '', priority: [p], dates: [], sort: 'date', manualOrder: []}));
    if (matrixSwap) {
        quadrants[0].name = 'At the pier';
        quadrants[0].scope = {projectIds: [], folderIds: [], tagIds: ['Q-tag'], types: ['task'],
            tagged: false, untagged: false};
    }
    quadrants[3].presentation = {groupBy: 'date', orderBy: 'date',
        orders: [{groupBy: 'date', orderBy: 'date', taskIds: ['Q-call', 'Q-desk']}]};
    const settings = put('matrixSettings', 'matrix', {showCompleted: true, quadrants});
    await submit([put('task', call.entityId, call.payload, '1'), settings]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, 8);
    for (const row of [...rows, settings]) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified Matrix editor seed, completed task, hidden list, tag and order.');
    process.exit(0);
}
if (matrixOrder) {
    const rows = [
        put('tag', 'R-primary', named('Harbor rounds')),
        put('tag', 'R-second', named('Night shift', 1)),
        task('R-plain', 'Read scale', 0),
        task('R-gate', 'Inspect gate', 10, {tagIds: ['R-second', 'R-primary'], content: '> **Check** [record](./log) e\u0301\r\n'}),
        task('R-pier', 'Check pier', 20, {tagIds: ['R-primary']}),
        task('R-hinge', 'Tighten hinge', 30, {parentId: 'R-gate'})
    ];
    await submit(rows);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, 7);
    for (const row of rows) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified Matrix order controls and nested tasks.');
    process.exit(0);
}
if (matrixCapture) {
    const seed = task('M-seed', 'Check the desk', 1, {content: '> **Log** [original](./log) e\u0301\r\n'});
    await submit([seed]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, 2);
    assert.deepEqual(fresh.entities.find(e => e.entityId === seed.entityId).payload, seed.payload);
    save('populated.json', fresh);
    console.log('Verified Matrix capture seed.');
    process.exit(0);
}
if (matrix) {
    const base = new Date();
    const rows = [
        ['gate', 'Inspect tide gate', 5, -2], ['pump', 'Commission pump', 3, null],
        ['line', 'Replace mooring line', 1, 1], ['signs', 'Order quay signs', 0, 8],
        ['crane', 'Book crane survey', 5, 8], ['key', 'Return dock key', 0, 0]
    ].map(([id, title, priority, offset], rank) => {
        const date = new Date(base.getFullYear(), base.getMonth(), base.getDate() + offset, 12);
        const start = [date.getFullYear(), date.getMonth() + 1, date.getDate()].map(n => String(n).padStart(2, '0')).join('-');
        return task('M-' + id, title, rank, {priority, schedule: offset === null ? null : {...allDay, start},
            content: rank === 0 ? '> **Gauge** [log](./log) e\u0301\r\n' : ''});
    });
    await submit([...rows, put('preference', 'desktopFeatures', {key: 'desktopFeatures', value: {rail: ['matrix']}})]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.entities.length, 8);
    for (const row of rows) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified the six relative-date Matrix tasks and enabled rail.');
    process.exit(0);
}
if (boardOptions) {
    const projectId = 'O-log', columnId = 'O-watch';
    const section = (id, name, rank) => put('column', id, {...named(name, rank), projectId});
    const seed = [
        list(projectId, 'Harbor survey', 0, {listType: 'task', layout: 'board'}),
        section(columnId, 'On watch', 0), section('O-next', 'Next watch', 10),
        put('tag', 'O-channel', {...named('East-channel'), color: '#4CA1FF', parentTagId: null}),
        put('tag', 'O-shoal', {...named('Shoal-soundings', 10), color: null, parentTagId: null}),
        task('O-early', 'Check the battery and the warning light on the green buoy at the end of the breakwater',
            0, {projectId, columnId, tagIds: ['O-channel', 'O-shoal'], priority: 3,
                content: '> **Gauge** [log](./log) e\u0301\r\n', schedule: {...allDay, due: '2026-03-05'}}),
        task('O-due', 'Handover', 1, {projectId, columnId, schedule: {...allDay, start: null, due: day}}),
        task('O-timed', 'Read the gauge', 2, {projectId, columnId: 'O-next',
            schedule: {mode: 'floating', timeZone: null, start: day + 'T23:30:00', due: '2026-03-03T00:00:00'}}),
        task('O-later', 'Check for fog', 3, {projectId, columnId: 'O-next'})
    ];
    await submit(seed);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, 10);
    for (const row of seed) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified two Board columns, two tags and four cards.');
    process.exit(0);
}
if (cardRanks) {
    const projectId = 'B-log', columnId = 'B-watch';
    const section = (id, name, rank) => put('column', id, {...named(name, rank), projectId});
    const seed = [
        list(projectId, 'Inspection log', 0, {listType: 'task', layout: 'board'}),
        section(columnId, 'On watch', 0), section('B-next', 'Next watch', 10),
        task('B-early', 'Earlier handover', 1024, {projectId, columnId}),
        task('B-later', 'Later handover', 2048, {projectId, columnId}),
        task('B-move', 'Inspect the breakwater', 3072, {projectId, columnId, progress: 35,
            content: '> **Gauge** [log](./log) e\u0301\r\n', priority: 3})
    ];
    await submit(seed);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, 7);
    for (const row of seed) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified two columns and three existing cards at 1024, 2048 and 3072.');
    process.exit(0);
}
if (timelineDisplay) {
    const projectId = account.inboxId;
    const closed = task('T-done', 'Send report', 3, {schedule: {...allDay, start: '2026-03-07'}});
    const seed = [
        put('column', 'T-desk', {...named('Desk', 10), projectId}),
        put('column', 'T-empty', {...named('On deck', 20), projectId}),
        put('tag', 'T-dock', {...named('Dock'), color: '#4CA1FF', parentTagId: null}),
        put('tag', 'T-sea', {...named('Sea', 10), color: '#169872', parentTagId: null}),
        task('T-map', 'Chart the route', 0, {columnId: 'T-desk', schedule: {...allDay, due: '2026-03-06'},
            priority: 5, tagIds: ['T-sea', 'T-dock'], content: '> **Gauge** [log](./log) e\u0301\r\n', checklist: [
                {id: 'T-fix', title: 'Take bearing', completed: false, sortOrder: '0', schedule: {...allDay, start: '2026-03-04'}},
                {id: 'T-log', title: 'Read log', completed: true, sortOrder: '1', schedule: {...allDay, start: '2026-03-05'}},
                {id: 'T-call', title: 'Call ahead', completed: false, sortOrder: '2'}
            ]}),
        task('T-tide', 'Check the tide', 1, {priority: 1, tagIds: ['T-dock'], schedule: {...allDay, start: '2026-03-03'}}),
        task('T-loose', 'Return radio', 2, {priority: 3}),
        closed
    ];
    if (timelineBlocks) {
        Object.assign(seed.find(row => row.entityId === 'T-map').payload, {
            schedule: {mode: 'floating', start: '2026-03-03T08:00:00', due: '2026-03-05T16:00:00', timeZone: null},
            reminders: [{id: 'T-before', anchor: 'start', offsetMinutes: -5},
                {id: 'T-end', anchor: 'due', offsetMinutes: -60}]
        });
    }
    const finished = [closed];
    if (timelineSections) {
        const returned = task('T-returned', 'Check compass', 4, {columnId: 'T-fog', schedule: allDay});
        finished.push(returned);
        closed.payload.columnId = 'T-source';
        Object.assign(seed.find(row => row.entityId === 'T-tide').payload, {columnId: 'T-fog', pinned: true});
        seed.unshift(put('column', 'T-source', {...named('Dispatch', 30), projectId}),
            put('column', 'T-fog', {...named('Watch', 40), projectId}), returned);
    }
    await submit(seed);
    await submit(finished.map(row => put('task', row.entityId,
        {...row.payload, status: 'completed', completedAt: '2026-03-07T12:57:00Z'}, '1')));
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, timelineSections ? 12 : 9);
    assert.equal(fresh.entities.find(e => e.entityId === 'T-done').payload.status, 'completed');
    save('populated.json', fresh);
    console.log('Verified Timeline tags, columns, checklist dates and a completed task.');
    process.exit(0);
}
if (layouts) {
    const projectId = account.inboxId;
    const column = (id, name, rank) => put('column', id, {...named(name, rank), projectId});
    const seed = [
        column('L-desk', 'Desk inspections', 0), column('L-opening', 'Morning rounds', -1),
        task('L-check', 'Check the desk', 0, {content: '> **Desk** [log](./log) e\u0301\r\n'}),
        task('L-meter', 'Read voltmeter', 1, {columnId: 'L-opening'}),
        task('L-station', 'Inspect station', 2, {columnId: 'L-desk', schedule: {...allDay, start: '2026-03-01', due: '2026-03-04'}}),
        task('L-log', 'Sign the log', 3, {columnId: 'L-desk', schedule: {...allDay, start: '2026-03-06'}}),
        put('viewSort', digest('project/' + projectId), {view: 'project', targetId: projectId, groupBy: 'section',
            orderBy: 'title', direction: 'ascending', manualOrder: []})
    ];
    await submit(seed);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, 8);
    for (const row of seed) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified Inbox with two sections, four tasks and scoped title order.');
    process.exit(0);
}
if (display) {
    const projectId = 'V-station';
    const check = task('V-check', 'Close the second station', 0, {projectId, content: 'Read the signed plan.'});
    const seed = [
        list(projectId, 'Second station', 0, {listType: 'task', color: '#52A6E3'}),
        check, task('V-desk', 'Check the desk', 0),
        list('V-pier', 'Pier', 1, {color: '#E97465'}),
        task('V-open', 'Open the gate', 1, {projectId: 'V-pier'}),
        task('V-note', 'Gate instructions', 2, {projectId: 'V-pier', itemType: 'note', content: '> **Signed** [plan](./log) e\u0301\r\n'})
    ];
    await submit(seed);
    await submit([put('task', check.entityId, {...check.payload, status: 'completed', completedAt: '2026-12-01T12:57:00Z'}, '1')]);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, 7);
    assert.equal(fresh.entities.find(e => e.entityId === 'V-check').payload.status, 'completed');
    save('populated.json', fresh);
    console.log('Verified Second station, a completed task with a preview, a mixed list and an Inbox task.');
    process.exit(0);
}
if (completedPages) {
    const projectId = 'P-station';
    const station = list(projectId, 'Second station', 0, {listType: 'task', color: '#52A6E3'});
    const other = task('P-other', 'Close the second station', 0, {projectId, content: 'Read the signed plan.'});
    const desk = task('P-desk', 'Check the desk', 0, {content: '> [Log](./log) **e\u0301**\r\nSee the signed plan.'});
    const receipts = Array.from({length: 57}, (_, i) => {
        const number = String(i + 1).padStart(2, '0');
        return task('P-' + number, 'Inspection receipt ' + number, 100 - i, {content: 'Read the signed plan.'});
    });
    await submit([station, desk, other, ...receipts]);
    const done = [...receipts, other].map((row, i) => put('task', row.entityId, {
        ...row.payload, status: 'completed', completedAt: new Date(Date.UTC(2026, 11, 1, 12, i)).toISOString().replace('.000Z', 'Z')
    }, '1'));
    const applied = await submit(done);
    assert.deepEqual((await submit(done)).results, applied.results);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, 61);
    for (const row of [station, desk, ...done]) assert.deepEqual(fresh.entities.find(e => e.entityId === row.entityId).payload, row.payload);
    save('populated.json', fresh);
    console.log('Verified 57 completed receipts, one active Inbox task and one completion in another list.');
    process.exit(0);
}
if (scopedOrder) {
    const projectId = 'O-dock';
    const fields = {projectId, schedule: allDay};
    // As in scoped-list-order, equal titles have the reverse ID order.
    const initial = [
        list(projectId, 'Dock orders', 0, {listType: 'task'}),
        task('O-z', 'Berth check', 0, {...fields, content: '> Second **berth** [log](./log) e\u0301\r\n'}),
        task('O-winch', 'Winch check', 1, fields),
        task('O-anchor', 'Anchor check', 2, fields),
        task('O-a', 'Berth check', 3, {...fields, content: 'First berth record'}),
        task('O-inbox', 'Collect receipts', 0)
    ];
    const applied = await submit(initial);
    assert.deepEqual((await submit(initial)).results, applied.results);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, initial.length + 1);
    for (const change of initial) assert.deepEqual(fresh.entities.find(e => e.entityId === change.entityId).payload, change.payload);
    save('populated.json', fresh);
    console.log('Verified Dock orders with four equal dates, tied titles and a separate Inbox task.');
    process.exit(0);
}
if (sectionRemoval) {
    const listID = 'K-shifts', boardID = 'K-board';
    const column = (entityId, name, rank, projectId = listID) => put('column', entityId, {...named(name, rank), projectId});
    const card = (id, name, columnId, fields = {}) => task(id, name, 5, {projectId: listID, columnId, ...fields});
    const recurring = card('K-wharf', 'Inspect the wharf', 'K-morning');
    const closed = card('K-closed', 'Signed in', 'K-morning', {parentId: 'K-root'});
    const completed = card('K-done', 'Checked and filed', 'K-archive');
    const board = {projectId: boardID};
    const initial = [
        list(listID, 'Wharf shifts', 0), list(boardID, 'Handover', 2, {layout: 'board'}),
        column('K-morning', 'Morning shift', 0), column('K-archive', 'Previous shift', 1),
        column('K-unchanged', 'Open checks', 2), column('K-evening', 'Evening shift', 3, boardID),
        column('K-destination', 'Next shift', 4, boardID), column('K-last', 'Late shift', 5, boardID),
        card('K-pin', 'Retain the duty list', 'K-morning', {pinned: true}),
        card('K-note', 'Handover procedure', 'K-morning', {itemType: 'note', content: '> Keep **these** [details](./log) e\u0301\r\n'}),
        card('K-root', 'Review the gate', 'K-morning'), closed, recurring, completed,
        card('K-safety', 'Keep the gate code', 'K-archive', {pinned: true}),
        card('K-stay', 'Leave untouched', 'K-unchanged'),
        card('K-log', 'Transfer the log', 'K-evening', {...board, content: 'Countersign at noon.'}),
        card('K-read', 'Read first mark', 'K-destination', board),
        card('K-lastpin', 'Late entry', 'K-last', {...board, pinned: true})
    ];
    await submit(initial);
    const seriesId = randomUUID();
    const series = {projectId: listID, linkedTaskId: recurring.entityId, mode: 'allDay', timeZone: null,
        originStart: day, span: null, frequency: 'daily', interval: 1, count: 3, nextIndex: 0, finished: false,
        template: {...recurring.payload, schedule: allDay}};
    const second = [
        ...[closed, completed].map(row => put('task', row.entityId, {...row.payload, status: 'completed', completedAt: stamp}, '1')),
        {...put('task', recurring.entityId, {seriesId, series}, '1'), operation: 'startTaskRepeat'}
    ];
    const applied = await submit(second);
    assert.deepEqual((await submit(second)).results, applied.results);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    assert.equal(fresh.entities.length, initial.length + 2);
    assert.equal(fresh.entities.find(row => row.entityId === seriesId).payload.linkedTaskId, 'K-wharf');
    save('populated.json', fresh);
    console.log('Verified Wharf shifts, Handover, a linked series, nested completion and pinned tasks.');
    process.exit(0);
}
if (sectionTransfer) {
    const projectId = 'J-harbor', origin = {projectId, columnId: 'J-section'};
    const initial = [
        list(projectId, 'Harbor office', 0, {listType: 'task'}),
        list('J-sounding', 'Sounding desk', 1024, {listType: 'task', layout: 'board'}),
        put('column', 'J-section', {...named('Soundings', 25), projectId}),
        task('J-staff', 'Read the staff', 7, {...origin, priority: 3, content: '> **Record** [reading](./log) e\u0301\r\n'}),
        task('J-pin', 'Survey constants', 1, {...origin, pinned: true}),
        task('J-child', 'Write down the reading', 2, {projectId, parentId: 'J-staff'}),
        task('J-done', 'Calibrate gauge', 8, origin)
    ];
    const applied = await submit(initial);
    const replay = await submit(initial);
    assert.deepEqual(replay.results, applied.results);
    const beforeClose = initial.filter(v => v.entityId !== 'J-child').filter(v => v.kind === 'task')
        .sort((a, b) => a.entityId < b.entityId ? -1 : 1)
        .map(row => [row.kind, row.entityId, row.payload.itemType, row.payload.status, row.payload.lifecycle,
            row.payload.pinned, row.payload.parentId]);
    const closed = initial.find(v => v.entityId === 'J-done');
    closed.payload = {...closed.payload, status: 'completed', completedAt: '2026-03-08T11:10:00Z'};
    await submit([put('task', closed.entityId, closed.payload, '1')]);
    const stale = [
        {...put('column', 'J-section', {projectId: 'J-sounding', view: 'list',
            memberStamp: digest(JSON.stringify(initial.filter(v => v.kind === 'task')
                .sort((a, b) => a.entityId < b.entityId ? -1 : 1)
                .map(row => [row.kind, row.entityId, row.payload.itemType, 'open', row.payload.lifecycle,
                    row.payload.pinned, row.payload.parentId, row.payload.columnId, null])))}, '1'), operation: 'moveSection'},
        {...put('column', 'J-section', {action: 'trashOpen', targetId: null,
            memberStamp: digest(JSON.stringify(beforeClose))}, '1'), operation: 'removeSection'}
    ];
    for (const change of stale) {
        const send = () => request('/v3/me/sync', {cursor, deviceId, mutations: [change]});
        const rejected = await send();
        assert.equal(rejected.results[0].error.code, 'section_changed');
        assert.deepEqual(rejected.changes, []);
        assert.deepEqual(await send(), rejected);
    }
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    for (const m of initial) assert.deepEqual(fresh.entities.find(e => e.entityId === m.entityId).payload, m.payload);
    save('populated.json', fresh);
    console.log('Verified Harbor office, Sounding desk, Soundings and four tasks.');
    process.exit(0);
}
if (sectionNames) {
    const projectId = 'H-log', atDesk = {projectId, columnId: 'H-desk'};
    const initial = [
        list(projectId, 'Inspection log', 9, {listType: 'task'}),
        put('column', 'H-desk', {...named('Desk', 0), projectId}),
        put('column', 'H-deck', {...named('Deck', 268435456), projectId}),
        task('H-plan', 'Read the signed plan', 7, {...atDesk, priority: 3, content: '> **Protect** [plan](./log) e\u0301\r\n'}),
        task('H-sign', 'Check signature', 2, {...atDesk, parentId: 'H-plan'}),
        task('H-list', 'Verify supplies', 8, {projectId, columnId: 'H-deck'})
    ];
    const applied = await submit(initial);
    const replay = await submit(initial);
    assert.deepEqual(replay.results, applied.results);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    for (const m of initial) assert.deepEqual(fresh.entities.find(e => e.entityId === m.entityId).payload, m.payload);
    save('populated.json', fresh);
    console.log('Verified Inspection log, two sections and three tasks.');
    process.exit(0);
}
if (tagRemoval) {
    const tag = (id, name, rank, parentTagId = null, color = null) =>
        put('tag', id, {...named(name, rank), parentTagId, color});
    const initial = [
        tag('D-parent', 'Inspections', 0), tag('D-left', 'Electrical', 0, 'D-parent', '#4CA1FF'),
        tag('D-right', 'Mechanical', 1, 'D-parent', '#35D870'), tag('D-root', 'Inventory', 1),
        task('D-panel', 'Calibrate control panel', 1, {tagIds: ['D-left', 'D-right'], priority: 3,
            content: '> **Record** [reading](./log) e\u0301\r\n'}),
        task('D-voltage', 'Record voltage', 2, {tagIds: ['D-left']}),
        put('savedFilter', 'D-filter', {...named('Electrical inspections'), match: 'all', conditions: [{tagId: 'D-left'}]}),
        put('viewSort', digest('tag/D-left'), {view: 'tag', targetId: 'D-left', orderBy: 'title',
            direction: 'ascending', groupBy: 'none', manualOrder: []})
    ];
    const applied = await submit(initial);
    const replay = await submit(initial);
    assert.deepEqual(replay.results, applied.results);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    for (const m of initial) assert.deepEqual(fresh.entities.find(e => e.entityId === m.entityId).payload, m.payload);
    save('populated.json', fresh);
    console.log('Verified Inspections, two child tags, Inventory, task memberships, filter and saved order.');
    process.exit(0);
}
if (tagMerge) {
    const source = 'M-harbor', target = 'M-nav', child = 'M-buoys', other = 'M-lookout';
    const tag = (id, name, rank, parentTagId = null, color = null) =>
        put('tag', id, {...named(name, rank), parentTagId, color});
    const order = id => put('viewSort', digest('tag/' + id), {view: 'tag', targetId: id, orderBy: 'title',
        direction: 'ascending', groupBy: 'none', manualOrder: []});
    const scope = {projectIds: [], folderIds: [], tagIds: [source, other], types: [], tagged: false, untagged: false};
    const options = {range: 'custom', from: '2026-11-01', to: '2026-11-30', lists: [account.inboxId], folders: [],
        tags: [source, other, target], statuses: ['open', 'completed'], priorities: [3, 5], group: 'tag',
        fields: ['title', 'progress', 'detail'], habits: false, events: true};
    const initial = [
        tag(source, 'Harbor', 0), tag(child, 'Buoys', 10, source, '#4CA1FF'),
        tag(target, 'Navigation', 20), tag('M-sound', 'Soundings', 30, target), tag(other, 'Lookout', 40),
        task('M-green', 'Survey the green buoy', 1, {tagIds: [child, source, other], priority: 3,
            content: '> **Record** [bearing](./buoy) e\u0301\r\n'}),
        task('M-red', 'Survey the red buoy', 2, {tagIds: [source, other, target]}),
        task('M-spare', 'Check the desk', 3, {tagIds: [child]}),
        put('series', 'M-daily', {projectId: account.inboxId, template: task('template', 'Daily watch', 6,
            {schedule: allDay, tagIds: [source, other]}).payload, originStart: day, mode: 'allDay', timeZone: null,
            span: null, frequency: 'daily', interval: 1, count: 5, nextIndex: 0, finished: false}),
        put('savedFilter', 'M-filter', {...named('Beacon survey'), match: 'all',
            conditions: [{any: [{tagId: source}, {tagId: other}]}]}),
        put('preference', 'captureDefaults', {key: 'captureDefaults', value: {projectId: null, date: 'none',
            durationMinutes: null, timedReminder: null, allDayReminder: null, tagIds: [source, other], recognizeDate: true}}),
        put('preference', 'summaryTemplates', {key: 'summaryTemplates', value: {
            templates: [{id: randomUUID(), name: 'Monthly review', options}]}}),
        put('matrixSettings', 'matrix', {showCompleted: false, quadrants: [5, 3, 1, 0].map((p, i) =>
            ({level: i + 1, name: '', emoji: '', priority: [p], dates: [], sort: 'date', manualOrder: [], ...(i === 2 ? {scope} : {})}))}),
        order(source), order(target)
    ];
    const applied = await submit(initial);
    const replay = await submit(initial);
    assert.deepEqual(replay.results, applied.results);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    for (const m of initial) assert.deepEqual(fresh.entities.find(e => e.entityId === m.entityId).payload, m.payload);
    save('populated.json', fresh);
    console.log('Verified Harbor, Navigation, two tag views and their references.');
    process.exit(0);
}
if (pins || inboxReplacement || tagPicker) {
    const survey = {projectId: 'B-survey', columnId: 'B-watch', tagIds: ['B-buoys']};
    const initial = tagPicker ? [
        list('B-survey', 'Survey notes', 1, {listType: 'task'}),
        put('column', 'B-watch', {...named('On watch'), projectId: 'B-survey'}),
        put('tag', 'B-buoys', {...named('Buoys'), color: '#4CA1FF', parentTagId: null}),
        put('tag', 'B-sound', {...named('Soundings', 10), color: null, parentTagId: 'B-buoys'}),
        task('B-green', 'Check the green buoy', 0, {...survey,
            content: '> **Protected** [bearing](./buoy) e\u0301\r\n', priority: 3, progress: 35}),
        task('B-red', 'Read the red buoy', 1, {...survey,
            checklist: [{id: 'B-log', title: 'Enter bearing', completed: false, sortOrder: '0'}]})
    ] : inboxReplacement ? [list('I-desk', 'Dispatch desk', 1, {listType: 'task'})] : [
        list('P-log', 'Inspection log', 1, {listType: 'task'}),
        put('preference', 'desktopFeatures', {key: 'desktopFeatures', value: {rail: ['focus', 'countdown']}}),
        task('P-desk', 'Check the desk', 1),
        put('viewSort', digest('project/P-log'), {view: 'project', targetId: 'P-log', orderBy: 'title',
            direction: 'descending', groupBy: 'none', manualOrder: []})
    ];
    const applied = await submit(initial);
    const replay = await submit(initial);
    assert.deepEqual(replay.results, applied.results);
    token = await login(randomUUID());
    const fresh = await snapshot(3);
    assert.equal(fresh.nextPageToken, null);
    for (const m of initial) assert.deepEqual(fresh.entities.find(e => e.entityId === m.entityId).payload, m.payload);
    save('populated.json', fresh);
    console.log(tagPicker ? 'Verified Survey notes and two tagged cards.' : inboxReplacement ? 'Verified Inbox and Dispatch desk.' :
        'Verified empty Completed, one Inbox task and an independent project sort.');
    process.exit(0);
}
if (smart) {
    const tonight = {...allDay, start: '2026-11-29'};
    const tomorrow = {...allDay, start: '2026-11-30'};
    changes.push(
        put('preference', 'captureDefaults', {key: 'captureDefaults', value: {
            projectId: 'A-empty', date: 'nextWeek', durationMinutes: null, timedReminder: null,
            allDayReminder: null, tagIds: [], recognizeDate: true, overduePlacement: 'bottom'
        }}),
        task('S-next', 'Listen for the buoy', 1, {projectId: 'A-board', schedule: tomorrow,
            content: '> **Protected** [bearing](./buoy)\r\n', tagIds: ['A-childTag'], progress: 35, priority: 3}),
        task('S-desk', 'Check the desk', 2),
        task('S-done', 'Pack the hydrophone', 3, {schedule: tomorrow}),
        task('S-due', 'Collect the log', 4, {schedule: {...tonight, due: tonight.start, start: null}}),
        task('S-span', 'Overnight passage', 5, {schedule: {...tonight, due: tomorrow.start}}),
        task('S-edge', 'Check the mooring', 6, {schedule: {...allDay, start: '2026-12-05'}}),
        task('S-later', 'Dispatch the chart', 7, {schedule: {...allDay, start: '2026-12-06'}}),
        task('S-hidden', 'Personal notes', 8, {schedule: tomorrow, projectId: 'A-hidden'}),
        task('S-archive', 'Retired buoy', 9, {schedule: tomorrow, projectId: 'A-archive'})
    );
}
const initial = await submit(changes);

const replay = await submit(changes);
assert.deepEqual(replay.results, initial.results);
assert.deepEqual(replay.changes, []);
const revise = (m, fields, version = '1') => put(m.kind, m.entityId, {...m.payload, ...fields}, version);
if (smart) await submit([revise(changes.find(m => m.entityId === 'S-done'),
    {status: 'completed', completedAt: '2026-11-29T13:00:00Z'})]);
const running = revise(timer, {phase: 'running', runId: randomUUID(), startedAt: stamp, changedAt: stamp});
await submit([revise(archive, {archived: true}), revise(closed[0], {status: 'completed', completedAt: stamp}),
    revise(closed[1], {status: 'abandoned'}), revise(closed[2], {lifecycle: 'trash'}), running]);
await submit([revise(running, {phase: 'paused', changedAt: day + 'T14:01:00Z', elapsedSeconds: 60}, '2')]);

const daily = changes.find(m => m.entityId === 'A-daily').payload;
const repeat = {...daily, linkedTaskId: linked.entityId, template: {...linked.payload, schedule: allDay}};
await submit([
    {...put('task', linked.entityId, {seriesId: 'A-evening', series: repeat}, '1'), operation: 'startTaskRepeat'},
    {...put('series', 'A-daily', {occurrenceKey: '1', skippedAt: stamp}, '1'), operation: 'skipOccurrence'}
]);
const replacement = {...daily.template, title: 'Weekly journal', schedule: {...allDay, start: '2026-03-05'}};
const split = put('series', 'A-daily', {scope: 'future', changedAt: stamp, occurrenceKey: '3', successorId: 'fd847120-5300-4c16-90fa-ac3d42c98d63',
    replacement, rule: {frequency: 'weekly', interval: 1, count: 2}}, '2');
await submit([{...split, operation: 'editOccurrence'}]);

if (duplicate) {
    const section = {projectId: 'C-project', columnId: 'C-column'};
    const schedule = {mode: 'instant', timeZone, start: '2026-03-12T14:00:00Z', due: '2026-03-12T15:00:00Z'};
    const occurrence = digest([schedule.mode, schedule.timeZone, schedule.start, schedule.due, 'start', '-5'].join('\n'));
    const head = task('C-linked', 'Evening inventory', 5, section);
    const done = task('C-done', 'Finished branch', 2, {...section, parentId: 'C-parent', progress: 80});
    const abandoned = task('C-abandoned', 'Dropped', 4, {...section, progress: 30});
    const trash = task('C-trash', 'Trashed', 6, section);
    const file = {...changes.find(m => m.entityId === 'A-file').payload, taskId: 'C-parent', commentId: null};
    const series = {...daily, projectId: 'C-project', template: {...daily.template, ...section, title: 'Morning inventory'}};
    await submit([
        put('listGroup', 'C-folder', named('Station', 536870912)),
        list('C-project', 'Field log', 0, {groupId: 'C-folder', layout: 'board', color: '#4772FA', emoji: '⚓'}),
        list('C-next', 'Destination', 1, {groupId: 'C-folder'}),
        put('column', 'C-column', {...named('Review'), projectId: 'C-project'}),
        task('C-parent', 'Inventory', 1, {...section, content: root.payload.content + '[Read](attachment:C-doc) Literal C-doc',
            checklist: root.payload.checklist, progress: 50, tagIds: ['A-childTag'], schedule,
            reminders: [{id: 'C-alarm', anchor: 'start', offsetMinutes: -5, snooze: {occurrence, fireAt: '2026-03-12T14:05:00Z'}}]}),
        done, task('C-active', 'Nested', 3, {...section, parentId: 'C-done'}), abandoned, head, trash,
        put('series', 'C-series', series),
        put('attachment', 'C-doc', file),
        put('attachment', 'C-series-file', {...file, ownerKind: 'series', taskId: 'C-series'}),
        put('comment', 'C-comment', {sortOrder: '0', taskId: 'C-parent', body: 'Private', createdAt: stamp, editedAt: stamp}),
        put('attachment', 'C-comment-file', {...file, commentId: 'C-comment'}),
        put('viewSort', digest('project/C-project'), {view: 'project', targetId: 'C-project', orderBy: 'manual',
            direction: 'ascending', groupBy: 'none', manualOrder: ['C-linked', 'C-done', 'C-parent', 'C-active']})
    ]);
    await submit([
        revise(done, {status: 'completed', completedAt: stamp}), revise(abandoned, {status: 'abandoned'}),
        revise(trash, {lifecycle: 'trash'}),
        {...put('task', head.entityId, {seriesId: 'C-evening', series: {...series, linkedTaskId: head.entityId,
            template: {...head.payload, schedule: allDay}}}, '1'), operation: 'startTaskRepeat'},
        {...put('series', 'C-series', {occurrenceKey: '1', skippedAt: stamp}, '1'), operation: 'skipOccurrence'}
    ]);
}

if (transfer) {
    const schedule = {mode: 'instant', timeZone, start: '2026-03-12T14:00:00Z', due: '2026-03-12T15:00:00Z'};
    const occurrence = digest([schedule.mode, schedule.timeZone, schedule.start, schedule.due, 'start', '-5'].join('\n'));
    const dated = {mode: 'floating', start: '2027-03-17T15:00:00', due: null, timeZone: null};
    const file = {...changes.find(m => m.entityId === 'A-file').payload, taskId: 'T-root', commentId: null};
    const child = task('T-child', 'Read pressure', 1, {parentId: 'T-root', tagIds: ['A-tag'],
        checklist: [{id: 'inner', title: 'Gauge 1', completed: true, sortOrder: '-1'}]});
    await submit([
        task('T-root', 'Check the desk', -9, {schedule, tagIds: ['A-childTag'], priority: 3, progress: 40,
            content: '**Порт** 🌿 e\u0301\r\n"Log" / \\ & < > + [read](attachment:T-file)',
            reminders: [{id: 'alarm', anchor: 'start', offsetMinutes: -5, snooze: {occurrence, fireAt: '2026-03-12T14:05:00Z'}}],
            checklist: [{id: 'spare', title: 'Spare radio', completed: false, sortOrder: '9007199254740993'},
                {id: 'radio', title: 'Radio', completed: true, sortOrder: '-2', schedule: dated}]}),
        child, task('T-level', 'Record reading', 2, {parentId: 'T-child'}),
        task('T-first', 'Read temperature', 0, {parentId: 'T-root', siblingOrder: '-9223372036854775808'}),
        put('attachment', 'T-file', file),
        task('T-parent', 'Checklist container', -8),
        task('T-target', 'Prepare the survey launch', -8, {parentId: 'T-parent', checklistMode: true, content: 'Keep **Markdown** intact.',
            progress: 35, checklist: [
                {id: 'dated', title: 'Launch the survey', completed: false, sortOrder: '0', schedule: dated},
                {id: 'checked', title: 'Check the air pressure', completed: true, sortOrder: '1'}]})
    ]);
    await submit([revise(child, {status: 'completed', completedAt: stamp})]);
}

if (board) {
    const low = '-9223372036854775808';
    await submit([
        put('column', 'B-column', {...named('Next watch', 5), projectId: 'A-board'}),
        put('column', 'B-empty', {...named('Night shift', 7), projectId: 'A-board'}),
        task('B-first', 'Earlier handover', 0, {...tree, cardOrder: low, siblingOrder: low}),
        task('B-null', 'Unassigned report', 0, {projectId: 'A-board'}),
        task('B-next', 'Next watch report', 0, {projectId: 'A-board', columnId: 'B-column', progress: 40,
            content: 'Keep **Markdown** intact.', checklistMode: true, checklist: [
                {id: 'dated', title: 'Launch the survey', completed: false, sortOrder: '-7',
                    schedule: {mode: 'floating', start: '2027-03-17T15:00:00', due: null, timeZone: null}},
                {id: 'checked', title: 'Check the air pressure', completed: true, sortOrder: '9007199254740993'}
            ]})
    ]);
}

if (sections) {
    const projectId = 'S-log';
    const schedule = {mode: 'instant', timeZone: 'America/New_York', start: '2026-03-07T07:30:17Z', due: '2026-03-07T08:10:17Z'};
    const occurrence = digest([schedule.mode, schedule.timeZone, schedule.start, schedule.due, 'start', '-5'].join('\n'));
    const reminders = [{id: 'S-alarm', anchor: 'start', offsetMinutes: -5, snooze: {occurrence, fireAt: '2026-03-07T07:35:17Z'}}];
    const north = {projectId, columnId: 'S-north'}, south = {projectId, columnId: 'S-south'};
    await submit([
        list(projectId, 'Inspection log', 9, {listType: 'task'}),
        put('column', north.columnId, {...named('North bench'), projectId}),
        put('column', south.columnId, {...named('South bench', 1), projectId}),
        put('column', 'S-empty', {...named('Spare bench', 2), projectId}),
        task('S-radio', 'Radio checks', '9007199254740993', {...north, priority: 5, schedule, reminders,
            content: '> Keep **all** [details](./log)\r\n'}),
        task('S-cable', 'Cable details', -7, {...north, parentId: 'S-radio', schedule: allDay}),
        task('S-tools', 'Unassigned tools', -1, {...north, priority: 1, schedule: {...allDay, start: '2026-03-08'}}),
        task('S-alpha', 'Alpha peer', 99, {...south, priority: 3,
            schedule: {...allDay, start: '2026-03-08', due: '2026-03-09'}}),
        task('S-zeta', 'Zeta peer', -77, south)
    ]);
}

if (calendarZones) {
    const at = hour => new Date(2026, 2, 7, hour).toISOString().replace('.000Z', 'Z');
    await submit([
        task('Z-handover', 'Check the New York handover', -5, {
            schedule: {mode: 'instant', timeZone: 'America/New_York', start: at(11), due: at(12)},
            content: '**Night watch** · 🌲 e\u0301\r\n> [Log](./handover)\r\n',
            tagIds: ['A-childTag'], priority: 3, focusEstimate: {unit: 'pomo', value: 2}
        }),
        task('Z-control', 'Leave the gauge unchanged', -4)
    ]);
}

if (timelineTasks) {
    const floating = (start, due) => ({mode: 'floating', timeZone: null,
        start: '2026-11-29T' + start + ':00', due: '2026-11-29T' + due + ':00'});
    await submit([
        list('T-log', 'Inspection log', 90, {listType: 'task', layout: 'board'}),
        task('T-pier', 'Inspect the east pier', -6, {schedule: floating('10:00', '11:30'),
            content: '**Inspection** · 🌲 e\u0301\r\n> [Map](./pier)\r\n', tagIds: ['A-childTag']}),
        task('T-radio', 'Test the harbor radio', -5, {schedule: floating('10:30', '11:30')}),
        task('T-tide', 'Report tide observations', -4, {schedule: {...allDay, start: '2026-11-29'}}),
        task('T-gauge', 'Read the December gauge', -3, {schedule: {...allDay, start: '2026-12-01'}}),
        task('T-desk', 'Check the desk', -2, arrange ? {
            content: '**Notebook** · e\u0301 🌲\r\n> [Map](./pier)\r\n', tagIds: ['A-tag'], priority: 3
        } : {})
    ]);
}

if (calendarPreferences) {
    await submit([task('C-nowruz', 'Inspect Nowruz inventory', -9, {
        schedule: {...allDay, start: '2026-03-21'}
    })]);
}

if (events) {
    await submit([put('event', 'E-lamp', {
        title: 'Inspect the signal lamp', sortOrder: '0',
        schedule: {mode: 'floating', start: '2026-12-01T12:00:00', due: '2026-12-01T13:00:00', timeZone: null},
        reminders: [{id: 'lamp-reminder', anchor: 'start', offsetMinutes: -15}]
    })]);
}

if (futureTasks) {
    const morning = {mode: 'instant', timeZone: 'America/New_York', start: '2027-03-13T14:00:00Z', due: null};
    const timed = task('template', 'Open the gate', -3, {schedule: morning,
        reminders: [{id: 'gate', anchor: 'start', offsetMinutes: -15}]});
    const note = task('template', 'Inspect the pier', -4, {
        schedule: {...allDay, start: '2027-03-10'}, content: '**Inspection** · 🌲\r\n> [Map](./pier)\r\n'});
    await submit([
        put('series', 'P-gate', {...daily, template: timed.payload, mode: 'instant',
            timeZone: morning.timeZone, originStart: '2027-03-13T09:00:00', count: 3}),
        put('series', 'P-pier', {...daily, template: note.payload, originStart: '2027-03-10', count: 3})
    ]);
}

if (linkedTasks) {
    const schedule = {mode: 'allDay', timeZone: null, start: '2026-11-26', due: null};
    const pump = task('L-pump', 'Inspect the pump', -9, {
        schedule, priority: 3, tagIds: ['A-childTag'], focusEstimate: {unit: 'pomo', value: 3},
        content: '**Inspection** · 🌲 e\u0301\r\n> [Pump instructions](https://example.invalid/pump)\r\n',
        checklist: [{id: 'bearing', title: 'Oil the bearings', completed: false, sortOrder: '0'}]
    });
    const child = task('L-check', 'Listen for vibration', 1, {parentId: pump.entityId});
    const note = put('comment', 'L-note', {taskId: pump.entityId, body: 'Read the port gauge', sortOrder: '0',
        createdAt: stamp, editedAt: stamp});
    const file = put('attachment', 'L-doc', {taskId: pump.entityId, commentId: null, fileName: 'Pump sheet.bin',
        sha256, byteLength: bytes.length, previewSize: 'medium', sortOrder: '0'});
    await submit([pump, child, note, file]);
}

if (dates) {
    const schedule = {...allDay, start: '2026-12-31'};
    const timeZone = 'America/New_York';
    const start = '2026-03-07T06:30:00Z', due = '2026-03-07T07:15:00Z';
    const occurrence = digest(['instant', timeZone, start, due, 'start', '-15'].join('\n'));
    await submit([
        put('preference', 'captureDefaults', {key: 'captureDefaults', value: {
            projectId: null, date: 'none', durationMinutes: 90, timedReminder: -5, allDayReminder: null,
            tagIds: [], recognizeDate: true
        }}),
        task('R-bell', 'Check the pressure gauge before the night shift', -10,
            {schedule: {mode: 'instant', timeZone: 'Europe/London', start: '2029-01-03T09:00:00Z', due: null},
             reminders: [['older', -45], ['today', -15], ['next', 0], ['last', 60]].map(([id, offsetMinutes]) =>
                 ({id, anchor: 'start', offsetMinutes})),
             content: '> **Protected** [pressure](./dial)\r\n', tagIds: ['A-childTag'], progress: 10}),
        task('R-spring', 'Inspection reminder', -12, {schedule: {mode: 'allDay', timeZone, start: '2027-03-15', due: null},
            reminders: [{id: 'unrelated-rule', anchor: 'start', offsetMinutes: 120}],
            content: '> **Protected** [inspection](./dock)\r\n', priority: 3, tagIds: ['A-childTag']}),
        task('R-night', 'Night watch', -11, {schedule: {mode: 'floating', timeZone: null,
            start: '2026-11-29T23:30:00', due: '2026-11-30T00:45:00'}}),
        task('D-zone', 'Berth change', -4, {schedule: {mode: 'instant', timeZone, start, due},
            content: '> **Protected** [log](./berth)\r\n', tagIds: ['A-childTag'], focusEstimate: {unit: 'pomo', value: 4},
            reminders: [{id: 'ring', anchor: 'start', offsetMinutes: -15, snooze: {occurrence, fireAt: null}}]}),
        task('D-offset', 'Inspect the tide recorder', -3, {schedule: {mode: 'instant', timeZone,
            start: '2026-03-07T14:00:00Z', due: '2026-03-09T13:00:00Z'}}),
        task('D-day', 'Dock inspection', -2, {schedule: {mode: 'allDay', timeZone, start: '2026-03-07', due: null}}),
        task('D-due', 'Dock receipt', -1, {schedule: {mode: 'floating', timeZone: null,
            start: null, due: '2026-12-31T00:30:00'}}),
        task('D-range', 'Calibrate the tide gauge', -8, {schedule, content: '> Keep **all** [details](./log)\r\n',
            progress: 35, priority: 3, tagIds: ['A-childTag'], focusEstimate: {unit: 'pomo', value: 3}}),
        task('D-probe', 'Thermometer calibration', -7, {schedule}),
        task('D-note', 'Tide table', -6, {itemType: 'note', content: 'Preserve this note.'})
    ]);
}

if (scopedFilter) {
    const base = new Date();
    const schedule = offset => {
        const value = new Date(base.getFullYear(), base.getMonth(), base.getDate() + offset, 12);
        const start = [value.getFullYear(), value.getMonth() + 1, value.getDate()].map(n => String(n).padStart(2, '0')).join('-');
        return {...allDay, start};
    };
    const north = {projectId: 'R-north', priority: 5};
    await submit([
        put('listGroup', 'R-folder', named('Field inspections', -3)),
        list('R-north', 'North station', -2, {groupId: 'R-folder'}),
        list('R-south', 'South station', -1, {groupId: 'R-folder'}),
        task('R-inside', 'Check tide gauge', 1, {...north, schedule: schedule(2), content: '> Keep **calibration** [notes](./log)\r\n'}),
        task('R-outside', 'Other desk', 2, {schedule: schedule(1)}),
        task('R-tagged', 'Check logbook', 3, {...north, schedule: schedule(1), tagIds: ['A-tag']}),
        task('R-late', 'Late inspection', 4, {...north, schedule: schedule(11)}),
        task('R-start', 'Departure', 5, {...north, schedule: schedule(0)}),
        task('R-end', 'Check dock', 6, {projectId: 'R-south', schedule: schedule(7)}),
        task('R-next', 'Recalibrate', 7, {...north, schedule: schedule(8)})
    ]);
}

if (deleteFilter) {
    const filter = (id, name, order, conditions) => put('savedFilter', id,
        {...named(name, order), match: 'all', editorMode: 'normal', conditions});
    const sort = id => put('viewSort', digest('filter/' + id), {view: 'filter', targetId: id,
        orderBy: 'title', direction: 'ascending', groupBy: 'none', manualOrder: []});
    await submit([
        filter('R-notes', 'Harbor notes', -3, [{projectId: 'A-board'}, {itemType: 'note'}]),
        filter('R-review', 'Station review', -2, [{folderId: 'R-folder'}, {keyword: 'tide gauge'}]),
        filter('R-all', 'All stations', -1, []),
        sort('R-review'), sort('R-all')
    ]);
}

if (search) {
    const projectId = 'F-log';
    const common = {projectId, priority: 3, tagIds: ['A-childTag']};
    await submit([
        list(projectId, 'Inspection log', 9),
        task('F-other', 'Check the desk', 20),
        task('F-b', 'Check the desk', 5, common),
        task('F-a', 'Check the desk', 5, {...common, content: '> Keep **all** [details](./log)\r\n'}),
        task('F-later', 'Desk check', 6, {...common, schedule: {...allDay, start: '2026-03-05'}}),
        task('F-span', 'Desk range', 7, {...common, schedule: {...allDay, due: '2026-03-04'}}),
        task('F-note', 'A desk note', 1, {projectId, itemType: 'note'})
    ]);
}

const final = await snapshot(3);
const examples = new Map(final.entities.map(e => [e.kind, e]));
assert.equal(examples.size, 19);
const invalid = Array.from(examples.values(), e => revise(e, {unrecognized: true}, e.version));
assert.deepEqual((await submit(invalid, true)).changes, []);
token = await login(randomUUID());
const fresh = await snapshot(3);
assert.equal(fresh.nextPageToken, null);
assert.equal(fresh.asOfSequence, final.asOfSequence);
assert.deepEqual(fresh.entities, final.entities);
for (const mutation of changes) {
    const entity = fresh.entities.find(e => e.entityId === mutation.entityId && e.kind === mutation.kind);
    if (entity.version === '1') assert.deepEqual(entity.payload, mutation.payload);
}
const lookup = id => fresh.entities.find(e => e.entityId === id).payload;
assert.equal(lookup('A-clock').phase, 'paused');
assert.equal(lookup('A-archive').archived, true);
assert.equal(lookup('A-completed').status, 'completed');
assert.equal(lookup('A-abandoned').status, 'abandoned');
assert.equal(lookup('A-trash').lifecycle, 'trash');
assert.deepEqual(lookup('A-daily').excludedIndexes, [1]);
assert.equal(lookup('A-daily').endBeforeIndex, 3);
assert.equal(lookup('fd847120-5300-4c16-90fa-ac3d42c98d63').frequency, 'weekly');
assert.equal(lookup('A-evening').linkedTaskId, linked.entityId);
save('populated.json', fresh);
console.log('Verified', fresh.entities.length, 'images across', examples.size, 'kinds, receipt replay and unknown-field rejection.');

// Keep the high-volume service replay and the UI tests on separate
// accounts. Both should run under the pinned per-account sync limit.
if (duplicate) {
    const script = fileURLToPath(import.meta.url);
    execFileSync(process.execPath, [script, join(directory, 'date-pilot'), '--date-pilot'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'notes'), '--notes'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'note-filter'), '--note-filter'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'writing'), '--writing'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'list-writing'), '--list-writing'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'task-links'), '--task-links'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'writing-actions'), '--writing-actions'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'block-writing'), '--block-writing'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'web-writing'), '--web-writing'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'inline-writing'), '--inline-writing'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'writing-views'), '--writing-views'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'batch-shift'), '--batch-shift'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'batch-date'), '--batch-date'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'batch-priority'), '--batch-priority'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'note-conversion'), '--note-conversion'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'calendar-overflow'), '--calendar-overflow'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'calendar-zones'), '--calendar-zones'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'calendar-clocks'), '--timeline'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'timeline'), '--timeline'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'mini'), '--timeline'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'placement'), '--timeline'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'calendar-preferences'), '--calendar-preferences'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'events'), '--events'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'arrange'), '--arrange'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'future'), '--future'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'linked'), '--linked'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'repeat')], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'board-options'), '--board-options'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'board-columns'), '--board-ranks'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'board-ranks'), '--board-ranks'], {stdio: 'inherit'});
    for (const folder of ['layouts', 'timeline-tray', 'timeline-navigation'])
        execFileSync(process.execPath, [script, join(directory, folder), '--layouts'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'timeline-blocks'), '--timeline-blocks'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'timeline-sections'), '--timeline-sections'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'timeline-display'), '--timeline-display'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'display'), '--display'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'completed-pages'), '--completed-pages'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'scoped-order'), '--scoped-order'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'pins'), '--pins'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'inbox'), '--inbox'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'tag-picker'), '--tag-picker'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'tag-merge'), '--tag-merge'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'tag-removal'), '--tag-removal'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'section-names'), '--section-names'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'section-transfer'), '--section-transfer'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'section-removal'), '--section-removal'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'section-restore'), '--section-restore'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'smart'), '--smart'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'ending')], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'dates'), '--dates'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'range'), '--dates'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'delete-filter'), '--delete-filter'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'reserved-matrix'), '--reserved-matrix'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'legacy-matrix'), '--legacy-matrix'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'matrix-transfer'), '--matrix-transfer'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'repeat-skip'), '--repeat-skip'], {stdio: 'inherit'});
    // Keep the no-write Calendar account pristine when exercising lost check-in replies.
    execFileSync(process.execPath, [script, join(directory, 'calendar-check-in'), '--calendar-activity'], {stdio: 'inherit'});
    for (const name of ['calendar-layers', 'calendar-activity', 'calendar-display']) {
        execFileSync(process.execPath, [script, join(directory, name), '--' + name], {stdio: 'inherit'});
    }
    for (const name of ['owned-event', 'owned-event-drag']) {
        execFileSync(process.execPath, [script, join(directory, name), '--owned-event'], {stdio: 'inherit'});
    }
    execFileSync(process.execPath, [script, join(directory, 'repeat-scope'), '--repeat-scope'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'repeat-anchors'), '--repeat-anchors'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'repeat-patterns'), '--repeat-patterns'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'matrix-batch'), '--matrix-batch'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'matrix-swap'), '--matrix-swap'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'matrix-editor'), '--matrix-editor'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'matrix-order'), '--matrix-order'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'matrix-capture'), '--matrix-capture'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'matrix'), '--matrix'], {stdio: 'inherit'});
    for (const name of ['scoped-filter', 'advanced-filter', 'preview-filter']) {
        execFileSync(process.execPath, [script, join(directory, name), '--scoped-filter'], {stdio: 'inherit'});
    }
    for (const name of ['saved-filter', 'member-filter']) {
        execFileSync(process.execPath, [script, join(directory, name), '--search'], {stdio: 'inherit'});
    }
    execFileSync(process.execPath, [script, join(directory, 'search'), '--search'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'mac')], {stdio: 'inherit'});
    // Capturing in a populated lane renumbers the copied project's original
    // cards. Use a separate account so test order cannot change that fixture.
    execFileSync(process.execPath, [script, join(directory, 'board'), '--board'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'transfer'), '--transfer'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'sections'), '--sections'], {stdio: 'inherit'});
    execFileSync(process.execPath, [script, join(directory, 'groups'), '--sections'], {stdio: 'inherit'});
}
