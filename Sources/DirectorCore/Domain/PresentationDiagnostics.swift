import Foundation

/// Coarse operation names used only by isolated performance/latency harnesses.
/// No query arguments, identifiers, paths, or rows are exposed.
public enum PresentationQueryOperation: String, Codable, Sendable {
    case directory
    case startup
    case quota
    case quotaHistory
    case library
    case taskSummaries
    case allSessions
    case allQuotas
    case allTokens
    case allInvocations
    case companionEvidence
    case findings
    case diagnostics
    case identity
}

/// Fixed, privacy-safe reasons why a session's parser coverage is partial.
///
/// Only fixed category membership for a derived session is persisted;
/// Settings exposes aggregate affected-session counts. Raw decoder messages,
/// line numbers, source paths, payloads, and session content never cross the
/// derived-index boundary.
public enum SessionCoverageDiagnosticReason: String, Codable, CaseIterable, Hashable, Sendable {
    case decoder = "decoder"
    case unrecognizedEvent = "unrecognized-event"
    case invocationExtraction = "invocation-extraction"
    case tokenUsage = "token-usage"
    case legacyUnknown = "legacy-unknown"
}

/// Number of partial sessions affected by each fixed reason. One session may
/// contribute to more than one category, so these values are not additive and
/// must not be presented as a partition of `partialCoverageSessionCount`.
public struct SessionCoverageDiagnosticCounts: Codable, Equatable, Sendable {
    public let decoder: Int
    public let unrecognizedEvent: Int
    public let invocationExtraction: Int
    public let tokenUsage: Int
    public let legacyUnknown: Int

    public init(
        decoder: Int = 0,
        unrecognizedEvent: Int = 0,
        invocationExtraction: Int = 0,
        tokenUsage: Int = 0,
        legacyUnknown: Int = 0
    ) {
        self.decoder = max(0, decoder)
        self.unrecognizedEvent = max(0, unrecognizedEvent)
        self.invocationExtraction = max(0, invocationExtraction)
        self.tokenUsage = max(0, tokenUsage)
        self.legacyUnknown = max(0, legacyUnknown)
    }

    public static let zero = SessionCoverageDiagnosticCounts()

    public subscript(reason: SessionCoverageDiagnosticReason) -> Int {
        switch reason {
        case .decoder: decoder
        case .unrecognizedEvent: unrecognizedEvent
        case .invocationExtraction: invocationExtraction
        case .tokenUsage: tokenUsage
        case .legacyUnknown: legacyUnknown
        }
    }
}

/// Small, bounded diagnostics projection for Settings and validation hosts.
public struct PresentationDiagnosticsSummary: Codable, Equatable, Sendable {
    public let metadata: PresentationIndexMetadata
    public let parserCoverageFindingCount: Int
    public let partialCoverageSessionCount: Int
    public let sessionCount: Int
    public let coverageReasonSessionCounts: SessionCoverageDiagnosticCounts

    public init(
        metadata: PresentationIndexMetadata,
        parserCoverageFindingCount: Int,
        partialCoverageSessionCount: Int,
        sessionCount: Int,
        coverageReasonSessionCounts: SessionCoverageDiagnosticCounts = .zero
    ) {
        self.metadata = metadata
        self.parserCoverageFindingCount = parserCoverageFindingCount
        self.partialCoverageSessionCount = partialCoverageSessionCount
        self.sessionCount = sessionCount
        self.coverageReasonSessionCounts = coverageReasonSessionCounts
    }
}

/// Coarse source-index lifecycle events used by isolated harnesses.
public enum SourceIndexPhase: String, Codable, Sendable {
    case started
    case completed
    case cancelled
    case failed
}
