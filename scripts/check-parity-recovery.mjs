// HTTP checks for a disposable deployment only. This script never runs
// maintenance commands. The operator controls the database between phases.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash, randomBytes, randomUUID} from 'node:crypto';
import {readFileSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

const [, , phase, directory] = process.argv;
if (!directory || process.argv.length !== 4 || !['seed', 'restart', 'restore'].includes(phase))
    throw Error('Usage: node scripts/check-parity-recovery.mjs seed|restart|restore /private/disposable-directory');

const origin = 'http://127.0.0.1:55433';
const save = (name, value) => writeFileSync(join(directory, name), JSON.stringify(value), {mode: 0o600, flag: 'wx'});
const read = name => JSON.parse(readFileSync(join(directory, name), 'utf8'));
const roles = ['owner', 'write', 'comment', 'read', 'outside'];
const sessions = new Map();
const route = list => '/v3/me/shared/' + list;

async function api(who, path, body, status = 200, access = sessions.get(who)?.accessToken) {
    const method = body === undefined ? 'GET' : 'POST';
    const response = await fetch(origin + path, {
        method, redirect: 'error', signal: AbortSignal.timeout(30000),
        headers: {'Content-Type': 'application/json', ...(access && {Authorization: 'Bearer ' + access})},
        body: JSON.stringify(body)
    });
    assert.equal(response.status, status, method + ' ' + path + ' returned ' + response.status);
    return response.json();
}

async function login(who, account) {
    const {deviceId, email, password} = account;
    assert.match(email, /^[a-f0-9-]{36}@example\.invalid$/);
    assert.match(password, /^[a-f0-9-]{36}$/i);
    const result = await api(null, '/v1/sessions', {deviceId, email, password});
    assert.equal(result.deviceId, deviceId);
    assert.equal(result.account.accountId, account.accountId);
    sessions.set(who, result);
}

async function command(list, who, action, data, status = 200, requestId = randomUUID()) {
    const result = await api(who, route(list), {action, data, requestId}, status);
    if (status === 200) assert.equal(result.applied, true);
    return result;
}

async function sharingFixture() {
    const users = {};
    for (const role of roles) {
        const credentials = {email: randomUUID() + '@example.invalid', password: randomUUID()};
        const account = await api(null, '/v1/accounts', credentials, 201);
        users[role] = {...credentials, accountId: account.accountId, deviceId: randomUUID()};
        await login(role, users[role]);
        for (const v of [2, 3]) await api(role, '/v' + v + '/me/upgrade', {});
    }

    const lists = [randomUUID(), randomUUID()];
    const taskId = randomUUID();
    for (const [index, list] of lists.entries()) {
        await command(list, 'owner', 'create', {name: ['Ridge', 'River'][index]});
        const payload = {projectId: list, title: 'Check trail ' + (index + 1), content: 'Track 🌳', priority: 3,
            status: 'open', lifecycle: 'active', sortOrder: '0', completedAt: null, checklist: [], schedule: null,
            reminders: [], columnId: null, parentId: null, cardOrder: '0', siblingOrder: '0', tagIds: [],
            itemType: 'task', pinned: false, progress: 0};
        const request = randomUUID();
        const data = {taskId, baseVersion: null, payload};
        await command(list, 'owner', 'task', data, 200, request);
        await command(list, 'owner', 'task', data, 200, request);
        for (const role of ['write', 'comment', 'read']) {
            await command(list, 'owner', 'invite', {email: users[role].email, permission: role});
            await command(list, role, 'respond', {accept: true});
        }
        for (const role of ['comment', 'read'])
            await command(list, role, 'task', {...data, taskId: randomUUID()}, 403);
    }
    await command(lists[1], 'owner', 'remove', {accountId: users.write.accountId});
    await command(lists[1], 'owner', 'invite', {email: users.outside.email, permission: 'comment'});
    const token = randomBytes(32).toString('base64url');
    for (const [version, key] of [token, randomBytes(32).toString('base64url')].entries())
        await command(lists[0], 'owner', 'setInviteLink',
                      {baseVersion: String(version), token: key, permission: 'comment', approval: true});
    await api('outside', route(lists[0]) + '/invitation', {token}, 404);
    return {users, lists, taskId};
}

async function inspect({lists, taskId}, baseline) {
    const snapshot = await api('personal', '/v3/me/snapshot');
    assert.equal(snapshot.nextPageToken, null);
    assert.equal(snapshot.asOfSequence, baseline.asOfSequence);
    assert.deepEqual(snapshot.entities, baseline.entities);
    const get = id => snapshot.entities.find(row => row.entityId === id).payload;
    assert.deepEqual(get('A-daily').excludedIndexes, [1]);
    assert.equal(get('A-daily').endBeforeIndex, 3);
    assert.equal(get('A-evening').linkedTaskId, 'A-journal');
    const file = get('A-file');
    const bytes = [];
    for (const index of [0, 1]) {
        const chunk = await api('personal', '/v3/me/attachments/A-file/chunks/' + index);
        assert.equal(chunk.sha256, file.sha256);
        assert.equal(chunk.byteLength, file.byteLength);
        bytes.push(Buffer.from(chunk.data, 'base64'));
    }
    assert.deepEqual(bytes.map(b => b.length), [262144, 37]);
    const digest = createHash('sha256').update(Buffer.concat(bytes)).digest('hex');
    assert.equal(digest, file.sha256);
    const details = [];
    for (const [index, list] of lists.entries()) {
        for (const role of roles) {
            const denied = role === 'outside' || (index === 1 && role === 'write');
            const detail = await api(role, route(list), undefined, denied ? 404 : 200);
            if (denied) continue;
            assert.equal(detail.permission, role);
            assert.equal(detail.tasks.length, 1);
            assert.equal(detail.tasks[0].id, taskId);
            assert.equal(detail.tasks[0].payload.projectId, list);
            assert.equal(detail.activity.filter(event => event.action === 'task').length, 1);
            if (role === 'owner') details.push({tasks: detail.tasks, members: detail.members, link: detail.inviteLink});
        }
    }
    const outsider = await api('outside', '/v3/me/sharing');
    assert.ok(outsider.lists.some(list => list.id === lists[1] && !list.joined));
    return {generation: snapshot.generation, cursor: snapshot.cursor, digest, details};
}

if (phase === 'seed') {
    execFileSync(process.execPath, [fileURLToPath(new URL('./seed-parity-fixture.mjs', import.meta.url)), directory],
                 {stdio: 'inherit'});
    save('sharing.json', await sharingFixture());
}
const fixture = read('sharing.json');
const personal = read('account.json');
assert.equal(personal.origin, origin);
const baseline = read('populated.json');
const before = phase === 'seed' ? null : read('before.json');
if (phase === 'restore') {
    const session = read('restart-session.json');
    const revoked = await api(null, '/v1/me', undefined, 401, session.accessToken);
    assert.equal(revoked.code, 'invalid_session');
    const rejected = await api(null, '/v1/sessions/refresh',
                               {deviceId: personal.deviceId, refreshToken: session.refreshToken}, 401);
    assert.equal(rejected.code, 'invalid_session');
}
await login('personal', personal);
if (phase !== 'seed') {
    for (const role of roles) await login(role, fixture.users[role]);
}
if (phase === 'restore') {
    const stale = await api('personal', '/v3/me/sync',
                            {deviceId: personal.deviceId, cursor: before.cursor, mutations: []}, 410);
    assert.equal(stale.code, 'sync_generation_changed');
}
const result = await inspect(fixture, baseline);
if (phase === 'seed') {
    save('before.json', result);
} else {
    assert.equal(result.generation === before.generation, phase === 'restart');
    assert.equal(result.digest, before.digest);
    assert.deepEqual(result.details, before.details);
    if (phase === 'restart') save('restart-session.json', sessions.get('personal'));
}
console.log(phase, 'verified', baseline.entities.length, 'images, recurrence, attachment bytes and five roles on two lists.');
if (phase === 'restore') console.log('Verified new generation, invalid access and refresh, and old cursor rejection.');
