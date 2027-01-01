# Account access and connections

[Apple behavior](README.md) · [Tests](testing/README.md) · [GUIDE1](../parity/groups/GUIDE1.md) · [SET3](../parity/groups/SET3.md)

## Account rules

[AccountClient](../../Sources/TaskovskySync/AccountClient.swift) keys a profile by server origin and account ID. The server assigns the Inbox ID. The [personal store](../../Sources/TaskovskySync/PersonalSync.swift) commits an Inbox task and its queued write together. After a restart the same frozen write can be retried. Signing out removes the active selection and local credential while retaining that account’s cached records and queue. Opening a different account does not expose those records. Account setup does not import local files. On a changed server generation or a rejected write the store moves the original intended image, frozen request if present and available receipt evidence into [parked drafts](../../Sources/TaskovskySync/ParkedDraft.swift) for that profile. These records are excluded from automatic replay.

[Connection settings](../../Sources/TaskovskySync/ConnectionSettings.swift) apply to one server origin in this installation. A new origin starts without a proxy. An existing profile without a mode starts with system settings. HTTP on loopback ignores system proxies and accepts only a local manual proxy. The Mac stores manual fields in Keychain, including inactive fields when switching modes. Signing out leaves that connection available for the next login at the same origin. A failed manual connection does not fall back to direct access.

## Mac controls

In account mode the [main window](../../Sources/Taskovsky/AccountShell.swift) stays separate from Settings. Opening a saved profile shows a disabled rail until the local workspace is ready. The account menu identifies the user and server. The sync control reports its state. Close leaves Taskovsky running. Use the Dock or Open Taskovsky in the menu bar to bring back the workspace. Closing the sign-in form clears the password. A failed title save reopens the editor with the draft. Quit ends the app after the title saves.

[Sign in](../../Sources/Taskovsky/AccountPanel.swift) with a server origin, email and password. Register creates an account and requests workspace upgrades through v3. Existing accounts can upgrade from the account menu. On a Mac with an existing local file, use Sign in from Settings or the File menu. Open Local Workspace returns to that file from the signed-out form.

Enter a server address and open [Connection settings](../../Sources/Taskovsky/ConnectionSheet.swift) before signing in, or use Account in Settings after signing in. Choose No proxy, HTTP proxy or Use system settings. The HTTP proxy needs an address and port. Test checks readiness with the entered settings without saving them. Save applies the selection even if you skipped Test. Escape cancels the check and discards unsaved changes.
