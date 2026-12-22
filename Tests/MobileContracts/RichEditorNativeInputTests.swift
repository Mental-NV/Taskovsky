#if DEBUG
import SwiftUI
import UIKit
import XCTest
import TaskovskyDomain
import TaskovskyWorkspace
@testable import TaskovskyMobile

final class MobileHostTests: XCTestCase {
    // The test bundle and app must use the same workspace types, including
    // when Xcode places the host's implementations in its Debug dylib.
    func testOneWorkspaceImplementationInHostedProcess() throws {
        var count: UInt32 = 0
        let paths = try XCTUnwrap(objc_copyImageNames(&count))
        defer { free(paths) }
        let name = String(cString: class_getName(WorkspaceFileRepository.self))
        var owners: [String] = []
        for path in UnsafeBufferPointer(start: paths, count: Int(count)) {
            let file = URL(fileURLWithPath: String(cString: path)).lastPathComponent
            guard file.hasPrefix("Taskovsky") || file == "MobileContracts" else { continue }
            var size: UInt32 = 0
            guard let classes = objc_copyClassNamesForImage(path, &size) else { continue }
            defer { free(classes) }
            if UnsafeBufferPointer(start: classes, count: Int(size)).contains(where: { String(cString: $0) == name }) {
                owners.append(file)
            }
        }
        XCTAssertEqual(owners.count, 1, owners.joined(separator: ", "))
    }
}

final class RichEditorNativeInputTests: XCTestCase {
    @MainActor func testUIKitKeepsMarkedTextLocalAndCommitsAtItsOriginalStyleBoundary() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousWindow = scene.keyWindow
        let harness = RichInputHarness()
        let window = UIWindow(windowScene: scene)
        let host = RichInputController(rootView: RichInputHarnessView(harness: harness))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previousWindow?.makeKey() }
        await fulfillment(of: [host.appeared], timeout: 5)
        window.layoutIfNeeded()
        let editor = try XCTUnwrap(input(in: window))
        XCTAssertTrue(editor.isFirstResponder || editor.becomeFirstResponder())
        editor.selectedRange = NSRange(location: 1, length: 0)

        editor.setMarkedText("a", selectedRange: NSRange(location: 1, length: 0))
        XCTAssertNotNil(editor.markedTextRange)
        XCTAssertTrue(harness.composing)
        XCTAssertEqual(harness.content.text, "aaa")
        XCTAssertEqual(harness.operationCount, 0)

        editor.setMarkedText("aa", selectedRange: NSRange(location: 2, length: 0))
        XCTAssertEqual(harness.content.text, "aaa")
        XCTAssertEqual(harness.operationCount, 0)
        editor.unmarkText()
        XCTAssertFalse(harness.composing)
        XCTAssertEqual(harness.content.text, "aaaaa")
        XCTAssertEqual(harness.content.runs, [.init(location: 3, length: 2, bold: true)])
        XCTAssertEqual(harness.operationCount, 1)
    }

    @MainActor private func input(in view: UIView) -> UITextView? {
        if let editor = view as? UITextView, editor.accessibilityIdentifier == "richFieldEditor" { return editor }
        return view.subviews.lazy.compactMap { self.input(in: $0) }.first
    }
}

private final class RichInputController: UIHostingController<RichInputHarnessView> {
    let appeared = XCTestExpectation(description: "Rich input became visible")

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        appeared.fulfill()
    }
}

@MainActor private final class RichInputHarness: ObservableObject {
    @Published var content = RichBody(text: "aaa", runs: [.init(location: 1, length: 2, bold: true)])
    @Published var selection = NSRange(location: 0, length: 0)
    @Published var composing = false
    private(set) var operationCount = 0

    func apply(_ edit: RichBodyEdit) -> Bool {
        do {
            content = try RichBodyEdit.applying([edit], to: content.text, rich: content)
            operationCount += 1
            return true
        } catch { return false }
    }
}

private struct RichInputHarnessView: View {
    @ObservedObject var harness: RichInputHarness

    var body: some View {
        PhoneRichTextInput(content: harness.content, selection: $harness.selection, composing: $harness.composing,
                           editable: true, read: { harness.content }, apply: harness.apply)
    }
}

/// Deterministic clock deliberately ignores cancellation to exercise stale timers.
@MainActor private final class FeedbackTestClock {
    lazy var lifetime = PhoneFeedbackLifetime { [weak self] _ in
        guard let self else { throw CancellationError() }
        await self.sleep()
    }

    private var registered = XCTestExpectation(description: "Feedback timer registered")
    private var pending: CheckedContinuation<Void, Never>?

    private func sleep() async {
        await withCheckedContinuation { wait in
            guard pending == nil else {
                XCTFail("Received a second timer before capturing the first")
                wait.resume()
                return
            }
            pending = wait
            registered.fulfill()
        }
    }

    struct Timer {
        let wait: CheckedContinuation<Void, Never>
        let expiry: Task<Void, Never>
        func advance() async {
            wait.resume()
            await expiry.value
        }
    }

    func next(_ channel: PhoneFeedbackLifetime.Channel) async throws -> Timer {
        let expiry = try XCTUnwrap(lifetime.pendingExpiry(in: channel))
        let result = await XCTWaiter.fulfillment(of: [registered], timeout: 5)
        XCTAssertEqual(result, .completed)
        let wait = try XCTUnwrap(pending)
        pending = nil
        registered = XCTestExpectation(description: "Feedback timer registered")
        return Timer(wait: wait, expiry: expiry)
    }
}

final class PhoneFeedbackLifetimeTests: XCTestCase {
    @MainActor func testIdenticalSuccessRestartsWindowAndOldTimerCannotClearNewMessage() async throws {
        let clock = FeedbackTestClock()
        let lifetime = clock.lifetime
        let model = PhoneWorkspaceModel(arguments: ["--qa-session", UUID().uuidString], feedbackLifetime: lifetime)
        model.showCreationNotice("Task added")
        let first = try await clock.next(.creation)
        model.showCreationNotice("Task added")
        let replacement = try await clock.next(.creation)
        await first.advance()
        XCTAssertEqual(model.creationNotice, "Task added")
        await replacement.advance()
        XCTAssertNil(model.creationNotice)
    }

    @MainActor func testCancelledSuccessCannotDismissPersistentReplacement() async throws {
        let clock = FeedbackTestClock()
        let lifetime = clock.lifetime
        var message = "Schedule updated"
        lifetime.replace(.schedule(.calendar)) { message = "" }
        let cancelled = try await clock.next(.schedule(.calendar))
        lifetime.cancel(.schedule(.calendar))
        message = "Could not save. Retry."
        await cancelled.advance()
        XCTAssertEqual(message, "Could not save. Retry.")
    }

    @MainActor func testIndependentSurfaceAndLifecycleLifetimes() async throws {
        let clock = FeedbackTestClock()
        let lifetime = clock.lifetime
        var expired: Set<String> = []
        lifetime.replace(.schedule(.calendar)) { expired.insert("calendar") }
        let calendar = try await clock.next(.schedule(.calendar))
        lifetime.replace(.schedule(.tasks)) { expired.insert("tasks") }
        let tasks = try await clock.next(.schedule(.tasks))
        lifetime.replace(.lifecycle) { expired.insert("lifecycle") }
        let lifecycle = try await clock.next(.lifecycle)
        await calendar.advance()
        XCTAssertEqual(expired, ["calendar"])
        await tasks.advance()
        await lifecycle.advance()
        XCTAssertEqual(expired, ["calendar", "tasks", "lifecycle"])
    }

    @MainActor func testBatchDismissAndNewEmissionAreIndependentOfOldExpiry() async throws {
        let clock = FeedbackTestClock()
        let lifetime = clock.lifetime
        let model = PhoneWorkspaceModel(arguments: ["--qa-session", UUID().uuidString], feedbackLifetime: lifetime)
        model.showBatchNotice("Tasks updated")
        let first = try await clock.next(.batch)
        model.clearBatchNotice()
        model.showBatchNotice("Tasks updated")
        let replacement = try await clock.next(.batch)
        await first.advance()
        XCTAssertEqual(model.batchNotice, "Tasks updated")
        await replacement.advance()
        XCTAssertNil(model.batchNotice)
    }
    @MainActor func testActualScheduleAndLifecycleExpireUndoAndPreserveNewErrors() async throws {
        let clock = FeedbackTestClock()
        let model = PhoneWorkspaceModel(arguments: ["--qa-session", UUID().uuidString],
                                        feedbackLifetime: clock.lifetime)
        await model.open()
        var document = try XCTUnwrap(model.document)
        let task = try XCTUnwrap(document.snapshot.workspace.tasks.first { $0.kind == .task && $0.dueDate != nil && $0.completedAt == nil })
        let error = await model.saveCalendarSchedule(.unschedule, taskID: task.id, expected: document.revision)
        XCTAssertNil(error)
        let schedule = try await clock.next(.schedule(.calendar))
        XCTAssertTrue(model.canUndoSchedule(in: .calendar))
        await schedule.advance()
        XCTAssertNil(model.scheduleNotice(in: .calendar))
        XCTAssertFalse(model.canUndoSchedule(in: .calendar))

        document = try XCTUnwrap(model.document)
        let saved = await model.performLifecycle(.complete, taskID: task.id, expected: document.revision)
        XCTAssertTrue(saved)
        let lifecycle = try await clock.next(.lifecycle)
        XCTAssertEqual(model.lifecycleNotice, "Task completed")
        XCTAssertTrue(model.canUndoLifecycle)
        document = try XCTUnwrap(model.document)
        _ = await model.performLifecycle(.complete, taskID: UUID(), expected: document.revision)
        let persistentError = try XCTUnwrap(model.lifecycleNotice)
        XCTAssertNotEqual(persistentError, "Task completed")
        await lifecycle.advance()
        XCTAssertEqual(model.lifecycleNotice, persistentError)
    }

    @MainActor func testActualLifecycleExpiryClearsUndoAndScheduleErrorCancelsOldTimer() async throws {
        let clock = FeedbackTestClock()
        let model = PhoneWorkspaceModel(arguments: ["--qa-session", UUID().uuidString],
                                        feedbackLifetime: clock.lifetime)
        await model.open()
        var document = try XCTUnwrap(model.document)
        let task = try XCTUnwrap(document.snapshot.workspace.tasks.first { $0.kind == .task && $0.dueDate != nil && $0.completedAt == nil })
        _ = await model.performLifecycle(.complete, taskID: task.id, expected: document.revision)
        let lifecycle = try await clock.next(.lifecycle)
        await lifecycle.advance()
        XCTAssertNil(model.lifecycleNotice)
        XCTAssertFalse(model.canUndoLifecycle)
        document = try XCTUnwrap(model.document)
        _ = await model.saveCalendarSchedule(.unschedule, taskID: task.id, expected: document.revision)
        let schedule = try await clock.next(.schedule(.calendar))
        document = try XCTUnwrap(model.document)
        await model.dropCalendarTask(.unschedule, taskID: UUID(), expected: document.revision)
        let persistentError = try XCTUnwrap(model.scheduleNotice(in: .calendar))
        XCTAssertNotEqual(persistentError, "Schedule updated")
        await schedule.advance()
        XCTAssertEqual(model.scheduleNotice(in: .calendar), persistentError)
    }

}
#endif
