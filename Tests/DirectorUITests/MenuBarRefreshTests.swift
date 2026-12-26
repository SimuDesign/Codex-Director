import Foundation
import XCTest
import SwiftUI
import DirectorCore
@testable import DirectorUI

@MainActor
final class MenuBarRefreshTests: XCTestCase {
    func testPopoverReusesRecentSnapshotAndRefreshesAtTwoMinutes() async throws {
        let stores = TestMemoryPreferences.makeStores()
        let clock = MenuBarTestClock(Date(timeIntervalSince1970: 2_000_000_000))
        let calls = CallCounter()
        let response = try JSONSerialization.data(withJSONObject: [
            "id": 2,
            "result": ["rateLimits": ["primary": [
                "usedPercent": 28,
                "windowDurationMins": 10_080,
                "resetsAt": 2_000_086_400
            ]]]
        ])
        let reading = CodexAccountUsageReading(
            transport: { _, _, _, _ in
                await calls.increment()
                return response
            },
            executableURL: URL(fileURLWithPath: "/synthetic/codex"),
            now: { clock.value }
        )
        let model = DirectorAppModel(
            classificationOverrides: stores.0,
            evaluationStore: stores.1,
            nowProvider: { clock.value },
            menuBarPreferences: MenuBarPreferences(memoryEnabled: true),
            accountUsageReading: reading
        )

        let first = await model.refreshMenuBarIfNeeded()
        XCTAssertEqual(first, .completed)
        clock.advance(by: 119)
        let recent = await model.refreshMenuBarIfNeeded()
        XCTAssertEqual(recent, .notDue)
        clock.advance(by: 1)
        let due = await model.refreshMenuBarIfNeeded()
        XCTAssertEqual(due, .completed)
        let readCount = await calls.value()
        XCTAssertEqual(readCount, 2)
        XCTAssertEqual(model.accountUsageSnapshot?.capturedAt, clock.value)
    }

    func testFreshAccountReadImmediatelyUpdatesHomeQuotaProjectionWithoutIndexing() async throws {
        let stores = TestMemoryPreferences.makeStores()
        let initialNow = Date(timeIntervalSince1970: 2_000_000_000)
        let clock = MenuBarTestClock(initialNow)
        let response = try JSONSerialization.data(withJSONObject: [
            "id": 2,
            "result": ["rateLimits": [
                "primary": [
                    "usedPercent": 8,
                    "windowDurationMins": 10_080,
                    "resetsAt": initialNow.addingTimeInterval(8 * 86_400).timeIntervalSince1970
                ],
                "secondary": [
                    "usedPercent": 18,
                    "windowDurationMins": 300,
                    "resetsAt": initialNow.addingTimeInterval(3_600).timeIntervalSince1970
                ]
            ]]
        ])
        let reading = CodexAccountUsageReading(
            transport: { _, _, _, _ in
                clock.advance(by: 20)
                return response
            },
            executableURL: URL(fileURLWithPath: "/synthetic/codex"),
            now: { clock.value }
        )
        let model = DirectorAppModel(
            classificationOverrides: stores.0,
            evaluationStore: stores.1,
            nowProvider: { clock.value },
            menuBarPreferences: MenuBarPreferences(memoryEnabled: true),
            accountUsageReading: reading
        )
        let indexedWeekly = try QuotaSnapshot(
            id: "indexed-weekly",
            capturedAt: initialNow.addingTimeInterval(-10),
            windowMinutes: 10_080,
            usedPercent: 45,
            resetsAt: initialNow.addingTimeInterval(8 * 86_400),
            limitID: "codex",
            limitName: "codex",
            confidence: .exact
        )
        let overview = QuotaOverviewSnapshot(
            identity: PresentationIdentity(databaseEpoch: "synthetic", dataGeneration: 1),
            window: CapabilityQueryWindow(
                start: initialNow.addingTimeInterval(-86_400),
                end: initialNow.addingTimeInterval(86_400),
                timeZone: TimeZone(secondsFromGMT: 0)!
            ),
            coverage: .complete,
            sources: [QuotaOverviewSourceSnapshot(
                id: "id:codex",
                name: "codex",
                current: indexedWeekly,
                daily: [QuotaOverviewDay(
                    day: initialNow,
                    observation: indexedWeekly,
                    usedPercentDelta: 12
                )]
            )]
        )

        XCTAssertEqual(model.presentationNow, initialNow)
        XCTAssertNil(model.lastIndexCompletedAt)

        let outcome = await model.refreshMenuBarIfNeeded()
        XCTAssertEqual(outcome, .completed)

        let accountUsage = try XCTUnwrap(model.accountUsageSnapshot)
        XCTAssertEqual(accountUsage.capturedAt, clock.value)
        XCTAssertEqual(model.presentationNow, clock.value)
        let home = QuotaOverviewModel(
            snapshot: overview,
            accountUsage: accountUsage,
            now: model.presentationNow,
            calendar: Calendar(identifier: .gregorian),
            selectedSourceID: "id:codex"
        )
        XCTAssertEqual(home.remainingPercent, 92)
        XCTAssertEqual(home.currentObservation?.id, "live-account-10080")
        XCTAssertEqual(home.shortRemainingPercent, 82)
        XCTAssertEqual(home.shortCurrentObservation?.id, "live-account-300")
        XCTAssertEqual(home.dailySnapshots.first?.usedPercent, 12)
        XCTAssertNil(model.lastIndexCompletedAt)
    }

    func testFutureAccountReadDoesNotAdvanceHomePresentationClock() async throws {
        let stores = TestMemoryPreferences.makeStores()
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let clock = MenuBarTestClock(now)
        let response = try JSONSerialization.data(withJSONObject: [
            "id": 2,
            "result": ["rateLimits": ["primary": [
                "usedPercent": 8,
                "windowDurationMins": 10_080,
                "resetsAt": now.addingTimeInterval(8 * 86_400).timeIntervalSince1970
            ]]]
        ])
        let reading = CodexAccountUsageReading(
            transport: { _, _, _, _ in response },
            executableURL: URL(fileURLWithPath: "/synthetic/codex"),
            now: { clock.value.addingTimeInterval(1) }
        )
        let model = DirectorAppModel(
            classificationOverrides: stores.0,
            evaluationStore: stores.1,
            nowProvider: { clock.value },
            menuBarPreferences: MenuBarPreferences(memoryEnabled: true),
            accountUsageReading: reading
        )

        let outcome = await model.refreshMenuBarIfNeeded()
        XCTAssertEqual(outcome, .completed)

        XCTAssertNil(model.accountUsageSnapshot)
        XCTAssertEqual(model.presentationNow, now)
        XCTAssertEqual(model.accountUsageError, "account_usage_incomplete")
    }

    func testFailedAccountReadWithoutSnapshotRemainsUnavailable() async {
        let stores = TestMemoryPreferences.makeStores()
        let model = DirectorAppModel(
            classificationOverrides: stores.0,
            evaluationStore: stores.1,
            menuBarPreferences: MenuBarPreferences(memoryEnabled: true)
        )

        let outcome = await model.refreshMenuBarIfNeeded()

        XCTAssertEqual(outcome, .completed)
        XCTAssertEqual(model.menuBarPresentation.state, .failed)
        XCTAssertEqual(model.menuBarPresentation.primaryValue, "—")
        XCTAssertFalse(model.menuBarPresentation.usesCachedValue)
    }

    func testDefaultEnabledConstructionDoesNotStartAccountRead() async throws {
        let stores = TestMemoryPreferences.makeStores()
        let calls = CallCounter()
        let response = try JSONSerialization.data(withJSONObject: ["result": [:]])
        let reading = CodexAccountUsageReading(
            transport: { _, _, _, _ in
                await calls.increment()
                return response
            },
            executableURL: URL(fileURLWithPath: "/synthetic/codex")
        )

        let model = DirectorAppModel(
            classificationOverrides: stores.0,
            evaluationStore: stores.1,
            menuBarPreferences: MenuBarPreferences(memoryEnabled: true),
            accountUsageReading: reading
        )

        XCTAssertTrue(model.menuBarEnabled)
        _ = model.menuBarPresentation
        let readCount = await calls.value()
        XCTAssertEqual(readCount, 0)
    }

    func testSnapshotWithoutWeeklyAllowanceRetriesOnNextPopoverRefresh() async throws {
        let stores = TestMemoryPreferences.makeStores()
        let calls = CallCounter()
        let response = try JSONSerialization.data(withJSONObject: [
            "id": 2,
            "result": [
                "rateLimits": ["primary": ["usedPercent": 12, "windowDurationMins": 60]]
            ]
        ])
        let reading = CodexAccountUsageReading(
            transport: { _, _, _, _ in
                await calls.increment()
                return response
            },
            executableURL: URL(fileURLWithPath: "/synthetic/codex"),
            now: { Date(timeIntervalSince1970: 2_000_000) }
        )
        let model = DirectorAppModel(
            classificationOverrides: stores.0,
            evaluationStore: stores.1,
            menuBarPreferences: MenuBarPreferences(memoryEnabled: true),
            accountUsageReading: reading
        )

        let firstOutcome = await model.refreshMenuBarIfNeeded()
        XCTAssertEqual(firstOutcome, .completed)
        XCTAssertNil(model.accountUsageSnapshot?.weeklyRemainingPercent)
        XCTAssertEqual(model.menuBarPresentation.primaryValue, "—")
        XCTAssertEqual(model.accountUsageError, "account_usage_incomplete")
        XCTAssertEqual(model.menuBarPresentation.state, .failed)
        XCTAssertFalse(model.menuBarPresentation.usesCachedValue)

        let secondOutcome = await model.refreshMenuBarIfNeeded()
        let readCount = await calls.value()
        XCTAssertEqual(secondOutcome, .completed)
        XCTAssertEqual(readCount, 2)
    }

    /// Runtime seam for the app's Scene binding: both Settings and
    /// MenuBarExtra must read the same observable store without rebuilding the
    /// model. This is the failure mode of the shipped 0.6.0 wiring, where a
    /// nested model change did not invalidate the App scene.
    func testSettingsToggleUpdatesLiveMenuBarInsertionBinding() {
        let preferences = MenuBarPreferences(memoryEnabled: true)
        let model = DirectorAppModel(menuBarPreferences: preferences)
        let insertionBinding = MenuBarInsertionBinding.make(preferences: preferences, model: model)

        XCTAssertTrue(insertionBinding.wrappedValue)
        model.setMenuBarEnabled(false)
        XCTAssertFalse(insertionBinding.wrappedValue)
        XCTAssertFalse(model.menuBarEnabled)

        insertionBinding.wrappedValue = true
        XCTAssertTrue(preferences.isEnabled)
        XCTAssertTrue(model.menuBarEnabled)
    }

    func testSharedAppPreferenceSynchronizesBindingsAcrossWindows() {
        let preferences = MenuBarPreferences(memoryEnabled: true)
        let firstWindowModel = DirectorAppModel(menuBarPreferences: preferences)
        let secondWindowModel = DirectorAppModel(menuBarPreferences: preferences)
        let firstInsertion = MenuBarInsertionBinding.make(preferences: preferences, model: firstWindowModel)
        let secondInsertion = MenuBarInsertionBinding.make(preferences: preferences, model: secondWindowModel)

        firstInsertion.wrappedValue = false
        XCTAssertFalse(secondInsertion.wrappedValue)
        XCTAssertFalse(secondWindowModel.menuBarEnabled)
        secondInsertion.wrappedValue = true
        XCTAssertTrue(firstInsertion.wrappedValue)
        XCTAssertTrue(firstWindowModel.menuBarEnabled)
    }

    func testMainManualRefreshIncludesAccountOnlyWhileMenuBarFeatureIsEnabled() throws {
        let stores = TestMemoryPreferences.makeStores()
        let reading = CodexAccountUsageReading(
            transport: { _, _, _, _ in Data() },
            executableURL: URL(fileURLWithPath: "/synthetic/codex")
        )
        let model = DirectorAppModel(
            classificationOverrides: stores.0,
            evaluationStore: stores.1,
            menuBarPreferences: MenuBarPreferences(memoryEnabled: true),
            accountUsageReading: reading
        )

        XCTAssertEqual(model.manualRefreshDomains, [.quota, .directory, .accountUsage])

        model.setMenuBarEnabled(false)
        XCTAssertEqual(model.manualRefreshDomains, [.quota, .directory])
    }

    func testMainManualRefreshOmitsAccountWithoutReader() {
        let model = DirectorAppModel(menuBarPreferences: MenuBarPreferences(memoryEnabled: true))

        XCTAssertEqual(model.manualRefreshDomains, [.quota, .directory])
    }
}

private actor CallCounter {
    private var count = 0

    func increment() { count += 1 }
    func value() -> Int { count }
}

private final class MenuBarTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Date

    init(_ value: Date) { storage = value }
    var value: Date { lock.lock(); defer { lock.unlock() }; return storage }
    func advance(by interval: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        storage = storage.addingTimeInterval(interval)
    }
}
