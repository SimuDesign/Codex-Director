import Foundation

/// Coalesces account-usage reads without serializing them behind source or
/// presentation work. The reader owns the one execution deadline; this lane
/// owns only admission, coalescing, and targeted cancellation.
@MainActor
final class AccountUsageRequestCoordinator {
    enum Intent: Equatable, Sendable {
        case passive
        case explicit
    }

    typealias Operation = @MainActor @Sendable () async -> AccountUsageRefreshResult

    private var activeTask: Task<AccountUsageRefreshResult, Never>?
    private var drainingTask: Task<AccountUsageRefreshResult, Never>?
    private var activeIntent: Intent?
    private var activeID: UInt64 = 0

    var isRunning: Bool { activeTask != nil }

    /// Every caller for the same in-flight account read awaits one result. An
    /// explicit request upgrades a passive read so a later lock/sleep/disable
    /// signal cannot discard user-admitted work.
    func request(intent: Intent, operation: @escaping Operation) async -> AccountUsageRefreshResult {
        if let activeTask {
            if intent == .explicit { activeIntent = .explicit }
            return await activeTask.value
        }

        if let drainingTask {
            _ = await drainingTask.value
            self.drainingTask = nil
            guard !Task.isCancelled else { return .cancelled }
            // A request may have been admitted while this caller was waiting
            // for process cleanup. Join it instead of launching a duplicate.
            if let activeTask {
                if intent == .explicit { activeIntent = .explicit }
                return await activeTask.value
            }
        }

        activeID &+= 1
        let requestID = activeID
        activeIntent = intent
        let task = Task { @MainActor in
            await operation()
        }
        activeTask = task
        let result = await task.value
        guard activeID == requestID else { return .cancelled }
        activeTask = nil
        activeIntent = nil
        return result
    }

    /// Cancels only an unclaimed passive read. If a manual/menu-bar request
    /// has joined it, the shared child remains owned by that explicit request.
    func cancelPassive() {
        guard activeIntent == .passive else { return }
        cancelActive()
    }

    func cancelAll() {
        cancelActive()
    }

    private func cancelActive() {
        activeID &+= 1
        if let activeTask {
            activeTask.cancel()
            drainingTask = activeTask
        }
        activeTask = nil
        activeIntent = nil
    }

    deinit {
        activeTask?.cancel()
        drainingTask?.cancel()
    }
}
