# Quote, fenced code and horizontal line

2027-01-02 · [NOTE2-07](../groups/NOTE2.md#note2-07) · [Test recipe](../../spec/testing/lists.md#insert-blocks) · [Plan](../evidence/NOTE2-07.json) `3e1300cbeb158aa76193955f96731a4f9b4ce7cec04340e5ad39b0473d3c448c`

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0 and .NET 10.0.404. Unchanged [TaskovskyNet pin](../README.md#pinned-inputs). [TickTick observation](../design/writing.md#quotes-code-blocks-and-dividers) on 8.2.20 (922), connected. Recoverable cleanup and restored Inbox disclosures checked after relaunch. No reference images retained.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `5e20284ab8f6aec4c94fb4d69e58dcfb1ce1e4ed` |
| Tests | `c9d50976afe21453138809b4797164fd4f678a05` |
| scripts | `5a0861ce7b3b686ad4462c212426905758828b4d` |

## Checks

- The [shared block tests](../../../Tests/TaskovskySyncTests/MarkdownBlockTests.swift) covered quote toggles, mixed line endings, UTF-16 ranges, selection, spacing, backtick runs and literal checkbox and link examples. Incomplete fences, unknown tags and attachments remained protected.
- The [hosted editor](../../../Tests/TaskovskyMacTests/AccountBlockWritingTests.swift) exercised stale and read-only refusal, slash insertion, Escape, the Quote shortcut, More and the text menu. Verified Undo, reinsertion, offline relaunch, missed success response, identical retry and a fresh download. The independent reader checked all six content revisions and eight full records.
- The signed Mac package passed strict deep signature checks. In the 1440 pt wide window, the Before and After paragraphs surrounded a rounded panel with a Code header, monospaced body and colored number. Checked the visible raw quote prefix on selection, hidden inactive syntax and caret under the divider. Verified ⇧⌘U, pointer insertion, Undo and reinsertion in a second account. Used plain paste for the exact phrase. Immersive retained focus. Detached More showed all three commands and Escape dismissed it. The six revisions and eight records matched before relaunch and after sign-out.
- The pinned disposable archive passed six contract checks and 34 service tests. The codec harness passed on Mac and iOS 27 with 30 codec and 74 semantic vectors. The comparator detected a synthetic shift of 180 pixels in 6,000.
- After the menu assertion correction, the fresh full Mac run passed 1,404 XCTest cases and 49 Swift Testing cases. The one skipped proxy test passed separately. All 42 independent readbacks and 30 Python tests passed.
- The iPhone app and both test bundles built. iOS 27 passed 211 contracts, 13 rich-description navigation tests and 305 sync tests including live replay. The phone run used shared sources `f12469f6ce474478e8596373c632307a650d3b2b` and sync tests `f39195d54ac72ff165f42d765d551709624e674a` before Mac-only drawing, test and reader changes.

The [earlier iOS 26.5 scheme](spelling.md) on tree `45045cc254cc4208fa371296b1bb4cdc6573948e` finished with all 211 contracts and 282 navigation tests passing. This result belongs to that tree only.

## Findings

- TextKit placed the hidden opening glyph in the preceding fragment, putting the panel against the quote. Anchoring to the newline restored the gap. Checked inactive code, numerals and the divider in Russian dark at 400 and 581 pt.
- The first run missed immediate reinsertion after Undo while the owner was refreshing. The next run reproduced the final text but the reader detected three saves instead of the expected single revision. A slow capture can cross the autosave delay. The regression now waits for the pinned six local saves and a current editable owner at each step. Keep rapid input spanning a save under review.
- In a separate signed trial the automation entered only ` = 42` from the English phrase. Pressing the physical P key produced Cyrillic з. Replaced only that letter with `pressure` using plain paste. Verified eight revisions including both probes, eight complete records and the final text on relaunch. No keyboard setting changes. Latin typing under this layout remains unproven.
- The first full run had one failure. The older [slash menu test](../../../Tests/TaskovskyMacTests/AccountWritingTests.swift#L67-L70) still expected sixteen entries. Updated the exact list to include Quote, Code Block and Horizontal Line.
- No matching Windows desktop or scored TickTick pairs. Recheck compact reference entry, 1×, composition, reduced motion and witness criteria on the final candidate. No gate credit.

## iPhone diagnostics

A separate test-without-building run on the same iOS 27 iPhone 17 used seven [navigation cases](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift). Large text and nested manager return passed. Five tests failed with eight assertions. These earlier issues are outside the block editor. Retry individually on fresh profiles and retain the UI hierarchy on failure.

- [Drawer](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L161-L175) found Today but reported it unhittable twice. [Archive](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L6551-L6567) did not reach the expected Archived detail or title control. Inspect the transition and the hit target on each screen.
- [Parent Tag](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L8951-L8963) still showed manager rows after discarding and reopening. [Highlight](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L1454-L1466) measured the trailing handle at 105.33 pt before and after dragging. Check presentation completion and native selection bounds.
- [Board](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L8364-L8381) stayed on Open without exposing the refusal notice. Recheck delivery of the drop and the visible message independently.
