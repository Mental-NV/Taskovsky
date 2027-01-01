# TaskovskyNet sync protocol

[Technical index](README.md) · [Plan](../README.md) · [Profile and atomic writes](architecture.md) · [Field map and commands](data.md) · [Qualification](../verification.md)

Use the [pinned server routes](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Program.cs) and implementations under `src/Server`. The executable client references are `client/Core/TaskovskyProfile*.cs`, `Replica*.cs` and `Wire.cs`. All paths below are relative to the configured server origin. No endpoint changes are required.

## Transport and identity

- Canonicalize to lowercase scheme, IDNA ASCII host, bracketed IPv6 and non-default port. Reject user info, non-root path, query, fragment and relative URLs. Use HTTPS with normal trust. Permit explicit HTTP development loopback only on localhost, 127.0.0.1 or [::1]. No automatic redirects, shared cookies or credential-bearing URL logs.
- Disable, inherit system proxy or configure manual HTTP proxy per origin. Validate host and port 1–65535, require username for password or domain, keep proxy credentials separate from bearer auth. For local HTTP use direct system mode or explicit local proxy. Manual proxy must handle loopback too. Apply between worker runs. Test with unauthenticated `GET /health/ready`, 200 ready vs 503 unavailable vs canceled vs transport failure. `GET /health/live` reports process liveness only.
- Send UTF-8 `application/json` with identity encoding, Bearer access on protected calls, no body for GET and session DELETE. Maximum request 8 MiB, payload 65,536 canonical UTF-8 bytes, accept valid compact responses through 24 MiB. Reject duplicate keys before decoding, NUL, invalid Unicode, nonintegral or unsafe JSON numbers, unknown required shapes and duplicate entity identities in a snapshot. Preserve exact Unicode and newline sequences. Use the current Core 30-second HTTP timeout as the starting value.
- Device, mutation, account and generation IDs are lowercase canonical UUIDs. Reuse the device UUID on every login and refresh on that installation and origin. Credentials and server-issued tokens are opaque. Treat the application session counter, server generation, upgrade epoch, entity version and account sequence as distinct values.

## Registration and session transitions

| Route | Request and effect |
| --- | --- |
| `POST /v1/accounts` | Public `{email,password}`. Trim outer ASCII spaces from email, use server ASCII rules, preserve password bytes, 15–128 Unicode scalars. 201 returns `{accountId,email,inboxId}`. On an ambiguous outcome allow sign-in instead of creating another account. |
| `POST /v1/sessions` | Public `{email,password,deviceId}`. 200 returns `{account,deviceId,accessToken,accessExpiresAt,refreshToken,refreshExpiresAt}`. Check identity before opening the matching profile. Login replaces that account’s previous session for this device only. |
| `POST /v1/sessions/refresh` | `{refreshToken,deviceId}`. Replace both credentials, serializing renewal. Access lasts up to 15 minutes, refresh up to 30 days, session up to 90 days. Expiries are exclusive UTC. Flush the rotated secret to Keychain before starting another rotation. |
| `GET /v1/me` | Confirm authenticated account and server Inbox. Reused email after deletion is a separate account. |
| `DELETE /v1/sessions/current` | Revoke while authorized, expect 204. Offline sign-out still clears the local active marker, credentials and delivery for this profile. Retain cache, queued edits and drafts. Forget is separate, confirmed with unsent counts. |
| `POST /v1/me/delete` | Online explicit destructive confirmation and `{password}`. Remove that local account and its queues only on confirmed 204. After a lost response retain data. A later 401 alone proves no deletion. |

During first sign-in show progress, cancel and retry. Never expose a partial account. Allow a bootstrapped active profile to reopen offline under the same user. On `invalid_session` refresh once and retry the original request with unchanged mutation bodies. After an ambiguous refresh, retry at most once with the saved secret. Rejection or device mismatch stops sends and requires reauthentication. Preserve that profile’s projection and offline work. Switching origin or account invalidates old callbacks even if two servers use matching IDs.

## Contract selection and snapshot

1. Use the stored contract or begin at 1. `GET /v1/me/snapshot`, `GET /v2/me/snapshot` and `GET /v3/me/snapshot` are contract-specific. On `409 unsupported_schema` below 3, probe the next supported snapshot, without writing. Never assume that signing in upgrades an account.
2. New registrations follow the Windows setup path through 2 then 3 before feature choices. For existing older accounts offer the corresponding explicit upgrade after warning and draining pending writes. Back up before transition. `POST /v2/me/upgrade` sends `{}` or an eligible optional `theme` seed. `POST /v3/me/upgrade` sends `{}`. Validate the exact `{schemaVersion,epoch}`, then snapshot that version. Repeat of the same target is idempotent at that version. Do not skip a version. `409 reserved_entity_id` retains v2 and reports the incompatible `occ_` identity without renaming data.
3. Each page supplies `{generation,asOfSequence,cursor,entities,nextPageToken}`. Store live images in a separate stage, at most 200 per page. Follow only the returned percent-escaped `?pageToken=…`. Snapshot lifetime is 15 minutes. Require the same generation, high-water sequence and cursor, the expected continuation and no duplicate keys. Avoid token loops.
4. At a null continuation, swap the stage, contract, position and projection in one transaction. Reject same-generation regression. Preserve same-generation outbox and retire covered receipts. For a changed generation park prior edits, frozen operations, accepted overlays, dependents and uncertain side effects as drafts before swapping. Reset dependent page positions. Never reuse old versions or submit an old draft automatically.
5. Reconcile file metadata, membership and activity for v3. Rebuild alarms after applying snoozes. Publish a ready marker only after durable initialization. Pull changes after the snapshot high water even when a previous page took minutes.

## Personal mutation loop

Use `POST /v1/me/sync`, `POST /v2/me/sync` or `POST /v3/me/sync` matching the installed contract. Start on launch, foreground, reconnection, local commit debounced by 350 ms, manual Sync Now and every 30 seconds while active. Coalesce wakes. Keep one worker and at most one active credential rotation per profile.

**Concrete v3 create** · Replace the sample cursor and device with the current ones. A task uses the actual project ID returned by the service. This example intentionally uses a non-UUID entity ID to exercise interoperable decoding.

```json
{
  "deviceId": "284c7d4c-67ec-45ef-a76b-b5a320e57142",
  "cursor": "<opaque current cursor>",
  "mutations": [{
    "mutationId": "eb3ec6ef-01f4-4e83-bbee-c7ea3fa8dc47",
    "operation": "put",
    "kind": "task",
    "entityId": "example_task-A",
    "baseVersion": null,
    "schemaVersion": 3,
    "dependsOn": [],
    "payload": {
      "projectId": "example_project",
      "title": "Plan review",
      "content": "**Draft**",
      "priority": 3,
      "status": "open",
      "lifecycle": "active",
      "sortOrder": "1024",
      "schedule": null,
      "completedAt": null,
      "checklist": [],
      "reminders": [],
      "columnId": null,
      "parentId": null,
      "cardOrder": "1024",
      "siblingOrder": "1024",
      "tagIds": [],
      "itemType": "task",
      "pinned": false,
      "progress": 0
    }
  }]
}
```

1. **Prepare.** Read effective rows in durable ordinal order. Stop at a waiting predecessor. Send at most one write per entity per request, at most 100 mutations, up to 20 distinct dependency UUIDs each. Use `baseVersion=null` for a new ID and the observed positive version string for an existing entity. Send complete `put` payloads. `delete` carries null. Other operations use [command bodies](data.md#special-operations). A task may depend on an earlier project create in the same batch or a previously accepted mutation on this device.
2. **Freeze.** Store IDs, bases, dependencies and exact mutation bytes transactionally before sending. Reuse the same bytes after crash, timeout, reauthentication in the same generation or a lost reply. Only cursor and batch composition may vary. The service identifies a receipt by account, generation, device and mutation ID and compares canonical mutation content. Changed input under that ID is `mutation_id_reused`. Do not resubmit rejections under new IDs automatically.
3. **Validate.** Require `{generation,results,changes,throughSequence,nextCursor,hasMore}`. Match request cursor, profile, generation, session counter, receipt count and order. Each result has `mutationId` and `status`. Accepted includes `version,sequence`, conflict includes `current` (image, tombstone or null), rejected includes `error:{code,message}`. A failed prerequisite produces `dependency_failed`. Independent writes can succeed in the same response.
4. **Apply.** Changes are consecutive `{sequence,entities}` groups after the applied position, at most 200 images per page and 64 per group. Each historical after-image is `{kind,entityId,version,schemaVersion,deleted,payload}`. A tombstone increments version and carries null payload. Validate all fields, continuity and final sequence equality before advancing. Persist all receipts, whole groups, next cursor, position and recomputed overlays atomically. Empty change page means unchanged sequence. Never advance to an accepted receipt’s sequence by inference.
5. **Drain.** Send `mutations: []` while `hasMore`. Hold accepted-but-unseen edits until the feed covers their sequence. Only then freeze a successor against the accepted version. Park it if a later change invalidated that base. A no-op put with a new ID advances the version. Duplicate receipt replay does not. Never overwrite a newer value with a historical conflict image.
6. **Reconcile.** Finish parent writes, reconcile and upload files, publish verified metadata and sync again. Hold edits dependent on team references until sharing refresh. Fetch shared details and activity. Re-run the ready queue if new work appeared. Do not schedule endless empty cycles for parked items, unsupported capabilities or failed attachments.

**Regression example.** The client has applied 40. A response accepts edit A at 245 but delivers changes through 240 with more pages. Show A once as an overlay. Restart, pull from 240 with no mutations, apply 241 through 245 and retire A. An edit B made while A was in flight uses A’s version only if the confirmed record still matches. With a remote edit at 246 in the same page, keep B as a recoverable draft. Repeat with the response to A lost before local commit and observe one server effect.

## Failures

| Signal | Required behavior |
| --- | --- |
| Offline, interrupted, timeout or 5xx | Outcome unknown. Keep frozen bytes. Retry with jittered exponential delay, 1 to 60 seconds, reset after progress. A server write may already have committed. |
| `429 rate_limited` | Respect integer seconds in Retry-After. Preserve order. |
| Conflict or rejection | Store the original request, user value, outcome and dependent successors as recoverable drafts together. Preserve individual receipts even when a parent failed. Continue independent edits. Offer read and copy where authorized. |
| `410 snapshot_expired` | Discard only the stage and restart. Keep the last projection. |
| `410 cursor_expired` | Resnapshot. Same-generation frozen bodies remain valid. This can follow list promotion. |
| `sync_generation_changed` or observed generation change | Stop sends and bootstrap. Preserve uncertain work as drafts. Server restore can invalidate sessions first. |
| `invalid_cursor`, `invalid_page_token`, `device_mismatch` | Stop the invalid request, check identity and reauthenticate. A replacement installation cannot replay another device’s pending submissions. |
| Unsupported schema above known range, malformed or unknown image, status or contract | Roll back the response. Keep the last verified projection read-only and all pending work. Show update required. Never strip unfamiliar data to force a successful write. |
| 400, 413 or 415 protocol failure | Diagnose the offending request. Split oversized envelopes at whole-mutation boundaries while retaining dependencies. Stop retrying an individually invalid body. |

## Attachment transport

All transfer routes require v3 access. Stage bytes, immutable intended owner and file ID in the same local transaction as capture or comment. Follow `AttachmentFiles.cs` for safe original names, including forbidden separators, reserved device names and trailing space or period. At most 20 task files, nine per comment, 10,240,000 bytes each. Handle quota and mismatch as visible file failures with retained local bytes.

1. Compute lowercase SHA-256. `GET /v3/me/files/{digest}/progress` returns `{ready,byteLength,chunks}`. Validate length and unique zero-based indices. Resume only missing chunks.
2. `PUT /v3/me/files/{digest}/chunks/{index}` sends `{byteLength,data}` with **total** length and base64 of that chunk. Chunk size 262,144 bytes, shorter last, one empty chunk for zero length. Verify `{ready:true}` before publishing. Re-sending an identical chunk is safe.
3. Publish personal `attachment` metadata as an ordinary mutation after verification, or use the shared `file` command. Only preview size can change in existing personal metadata. A staged blob alone has no visible remote owner.
4. Read `GET /v3/me/attachments/{id}/chunks/{index}` or `GET /v3/me/shared/{list}/files/{file}/chunks/{index}`. Validate `{byteLength,sha256,data}`, each length and final digest before preview, copy, Save As or atomic cache replacement. Scope cache access by membership and live owner. Network failure may use previously verified authorized bytes. A denial must never fall back to cache.
5. Exercise interrupted transfers, empty and maximum files, corrupt chunk, file-only comment, delete while queued, parent purge and denied download. A fresh profile downloads bytes on demand.

## Shared lists and activity

Refresh `GET /v3/me/sharing` for lists, assignments, notifications, unread count, recent invites and capabilities. Store the last supported set for offline decisions. `GET /v3/me/shared/{list}` reads each joined list, with membership checked per request. Use a scoped task key `shared/<list UUID>/<task ID>`. Preserve distinct rows even when two lists use the same task ID.

Send `POST /v3/me/shared/{list}` with a durable `{requestId,action,data}` per command. List and request IDs are canonical UUIDs. Retry an uncertain command with the same list and full body. Validate `applied:true` and the batch’s `invitationErrors`. Changed replay is `409 request_id_reused`. Refresh overview and joined details before retiring successful queue entries. Treat `shared_list_unavailable` as access loss. Recompute lists, badge, filters, ranks, assignees, reports, files and active windows. Never rewrite a rejected shared change as a personal one.

| Action family | Data and constraints |
| --- | --- |
| `create`, `rename`, `invite`, `inviteMany`, `respond` | Name, or email or emails and permission, or accept boolean respectively. Recipient failures are individually reported on batch invitations. |
| `shareProject` | Flush outstanding personal list edits and verified files first. Supply projectId plus email or emails and permission, or projectId plus link. Promotion transfers data and references. All recipients failing rolls it back. Snapshot personal data again after success. |
| `setInviteLink`, `joinLink`, `reviewRequest`, `withdrawRequest` | Settings use baseVersion, token, permission and approval. Format `<origin>/webapp/#join/<list>/<token>` using 32 random bytes encoded as unpadded base64url. Preview via `POST /v3/me/shared/{list}/invitation` with `{token}`. Join uses that same data. Review sends accountId and accept. Withdrawal sends an empty object. Rotation invalidates pending access. |
| `permission`, `transfer`, `remove`, `leave`, `read` | Use accountId and permission, accountId, accountId, empty object and event respectively. Ownership must transfer before an owner leaves. |
| `capture`, `captureTemplate`, `task`, `assign`, `deleteTask` | Capture uses taskId, full payload, nullable assigneeId and recurrence. Template expansion uses items and tags. Changes use taskId and baseVersion plus payload or accountId as applicable. Preserve the shared recurring head and assignee. |
| `comment`, `deleteComment`, `file`, `deleteFile` | Comment uses taskId, commentId, baseVersion and body for a write. File uses taskId, fileId and nullable commentId plus name, mediaType and sha256 for a write. |

Owner manages membership. Owner and `write` can edit and assign. `comment` can discuss and attach to their own comments. `read` can view. Apply the server’s per-action restrictions, including ownership checks, again after refreshing permissions. Capabilities and rights are independent. Compare `SharedLists*.cs` and `tests/contract/sharing.test.mjs` before enabling an action.

Personal history is independent of both queues. `GET /v3/me/activity?generation=G&through=H&after=S.P` fixes H to the applied sequence for the pass. Start at `0.0`. Persist `{generation,through,entries,more,next}` as whole pages up to 128 entries ordered by sequence and position. Continue to `H.64`. Replace pending markers when matched, show a move under both projects and retain undated earlier changes. Reset on generation change. No separate write endpoint exists for this feed.
