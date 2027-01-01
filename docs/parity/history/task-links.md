# Insert and follow task links

2027-01-01 · [NOTE2-03](../groups/NOTE2.md#note2-03) · [Test recipe](../../spec/testing/lists.md#insert-and-follow-task-links) · [Plan](../evidence/NOTE2-03.json)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0 and .NET 10.0.404. Unchanged [TaskovskyNet pin](../README.md#pinned-inputs). The [reference trial](../design/writing.md#task-links) covered a selection, Add Link, Escape and filtered suggestions in TickTick 8.2.20 (922). Both marked tasks verified in recoverable Trash. No addresses imported or matched images measured.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `216e666f0fdf1f0aad9562d6b3736d5a44ef1a27` |
| Tests before the [phone input changes](conversion.md#iphone-reruns) | `a4dbef7dd262dafc0c1f534aa5b4cdf8b4a3a05c` |
| scripts | `5e37eb211b06cfa5958fc1f7171f8b1e7b5ed91a` |
| Sources/TaskovskySync | `a5bab83111b675d8d647876ffc51e6990c416dd2` |

## Checks

- [Shared tests](../../../Tests/TaskovskySyncTests/MarkdownLinkTests.swift) covered exact ranges, validation, changed sources, Markdown escaping, protected syntax, query boundaries and title order. Verified shared and personal tasks with identical IDs and revoked permission in [replica tests](../../../Tests/TaskovskySyncTests/ReplicaTests.swift).
- [Mac regression](../../../Tests/TaskovskyMacTests/AccountTaskLinkTests.swift) checked session, wrong server, Trash, failed source save, moved target, folded ancestor, history and arrow wrap. Four focused runs with separate profiles each confirmed lost receipt, identical retry, download and one revision across eleven records. Inspected private frames at 1140 pt in English light and 581 and 400 pt in Russian dark. The editing line exposed source and the inactive line displayed both labels and the literal suffix.
- Strict deep signature check passed. In the signed app copied the raw address through More and pasted it in the description. Followed with the pointer menu. ⌘K opened Add Link on the selected URL. An invalid URL retained both fields and showed an error. Reopened immediately after the named link, changed the label and escaped. Reopened with the original label, renamed, followed, removed the link and retained the name. Cancelled full search for Survey. Return inserted Radio from Bay.
- Three suggestions with alpha highlighted. Down, Return, Undo and Redo preserved the first link's identity. Click inserted the completed destination. Escape retained the final query. After relaunch, ⌘-click on the second label opened Completed with the task focused. The first selected beta in Inbox. [Independent checks](../../../scripts/check-parity-notes.mjs) before restart and after sign-out confirmed all twelve source revisions and all eleven complete records.
- Fresh pinned archive produced 30 codec and 74 semantic cases. Apple codec harness passed on Mac and iOS 27. Six contracts and 34 service cases passed. iPhone build compiled app and both test bundles. iOS 27 passed 297 sync tests including live replay. Thirty script tests and the comparator self-test passed.
- Mac suite passed 1,391 XCTest cases and 49 Swift Testing cases. The opt-in proxy test passed separately. All 38 independent service checks passed. The iPhone build also included the separate capture test timing trial (Tests tree `543bf8ec8c5c64d19e9ac29f0c51ae57e3560564`).

## Findings

- iOS 27 ran 211 contracts and ten selected navigation cases successfully, including Board, conversion and capture. The next drawer case missed Today twice at [line 170](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L170) after cancelling capture and repeatedly waited 60 seconds for animation completion. The full iOS 26.5 rerun uses the [updated testing helpers](conversion.md#iphone-reruns). Keep both checks open.
- A split surrogate range converted to an entire emoji. The edit and query now explicitly require composed character boundaries. The first hosted run did not show a list. Four fresh runs passed with extra focus and selection assertions. The separate popup appeared in the signed window but the main accessibility tree missed its rows. Check VoiceOver and repeat with a cold window.
- Shift-F10 did not open the context menu. Used the pointer menu, ⌘K and keyboard selection. The automation timed out on a second context menu read. The menu remained open and search completed on reconnect. Verify popup focus, search button labels, native keyboard context access, system Reduce Motion, Windows execution and the four reference cases before closing any gate.
