import Foundation

/// Transient local roots only. Desktop project IDs, names and metadata are not retained.
public protocol CodexDesktopProjectInventoryReading: Sendable {
    func readRoots() async throws -> [ScanRoot]
}

public enum CodexDesktopProjectReadError: Error, Sendable, Equatable {
    case unavailable
    case invalidResponse
    case limitExceeded
}

/// Read-only projection of the experimental desktop project/list endpoint.
/// Every page must succeed before any roots are returned.
public struct CodexDesktopProjectReading: CodexDesktopProjectInventoryReading, Sendable {
    private let executableURL: URL?
    private let homeDirectory: URL
    private let exchange: CodexAccountUsageReading.Exchange

    public init(executableURL: URL?, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.executableURL = executableURL
        self.homeDirectory = homeDirectory
        self.exchange = { url, request, timeout, limit in
            try await CodexAppServerProcess.exchange(executableURL: url, request: request, timeout: timeout, maxOutputBytes: limit)
        }
    }

    public init(
        executableURL: URL? = URL(fileURLWithPath: "/synthetic/codex"),
        homeDirectory: URL,
        transport: @escaping CodexAccountUsageReading.Exchange
    ) {
        self.executableURL = executableURL
        self.homeDirectory = homeDirectory
        self.exchange = transport
    }

    public func readRoots() async throws -> [ScanRoot] {
        guard let executableURL else { throw CodexDesktopProjectReadError.unavailable }
        let maxBytes = 2 * 1024 * 1024
        // Bound the entire inventory, including pagination and process startup.
        let deadline = ProcessInfo.processInfo.systemUptime + 15
        var cursor: String?
        var seenCursors = Set<String>()
        var paths = Set<String>()
        for _ in 0..<20 {
            try Task.checkCancellation()
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { throw CodexDesktopProjectReadError.unavailable }
            var params: [String: Any] = ["limit": 100]
            if let cursor { params["cursor"] = cursor }
            let messages: [[String: Any]] = [
                ["id": 1, "method": "initialize", "params": [
                    "clientInfo": ["name": "codex_director", "title": "Codex Director", "version": "1.7.3"],
                    "capabilities": ["experimentalApi": true]
                ]],
                ["method": "initialized", "params": [:]],
                ["id": 2, "method": "project/list", "params": params]
            ]
            var request = Data()
            for message in messages {
                request.append(try JSONSerialization.data(withJSONObject: message))
                request.append(0x0a)
            }
            let response: Data
            do {
                response = try await exchange(executableURL, request, min(10, remaining), maxBytes)
            } catch {
                if Task.isCancelled { throw CancellationError() }
                throw CodexDesktopProjectReadError.unavailable
            }
            guard response.count <= maxBytes else { throw CodexDesktopProjectReadError.limitExceeded }
            guard let object = try? JSONSerialization.jsonObject(with: response) as? [String: Any],
                  object["error"] == nil,
                  let result = object["result"] as? [String: Any],
                  let projects = result["data"] as? [[String: Any]],
                  projects.count <= 100 else { throw CodexDesktopProjectReadError.invalidResponse }
            for project in projects {
                guard let roots = project["roots"] as? [[String: Any]], roots.count <= 100 else {
                    throw CodexDesktopProjectReadError.invalidResponse
                }
                for root in roots {
                    guard let path = root["path"] as? String else { throw CodexDesktopProjectReadError.invalidResponse }
                    // Virtual projects have no roots. Reject unsafe roots without walking them.
                    if let safePath = Self.safePath(path, homeDirectory: homeDirectory) { paths.insert(safePath) }
                }
            }
            guard paths.count <= 2000 else { throw CodexDesktopProjectReadError.limitExceeded }
            if result["nextCursor"] == nil || result["nextCursor"] is NSNull {
                return paths.sorted().map {
                    ScanRoot(id: CodexProjectRegistryReader.stableProjectID(for: $0),
                             url: URL(fileURLWithPath: $0), scope: .project, kind: .projects)
                }
            }
            guard let next = result["nextCursor"] as? String, !next.isEmpty, next.utf8.count <= 4096,
                  seenCursors.insert(next).inserted else { throw CodexDesktopProjectReadError.invalidResponse }
            cursor = next
        }
        throw CodexDesktopProjectReadError.limitExceeded
    }

    private static func safePath(_ path: String, homeDirectory: URL) -> String? {
        guard path.hasPrefix("/"), path.utf8.count <= 4096,
              !path.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7f }),
              !path.split(separator: "/").contains("..") else { return nil }
        let url = URL(fileURLWithPath: path).standardizedFileURL
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL.path
        let home = homeDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        // Do not allow broad filesystem roots, system directories, or home itself.
        let protected = ["/", "/Users", "/Applications", "/Library", "/System", "/private", "/var", "/tmp", home]
        guard !protected.contains(url.path), !protected.contains(resolved),
              !home.hasPrefix(resolved + "/"),
              !["/System/", "/Library/", "/Applications/", "/private/var/db/"].contains(where: { resolved.hasPrefix($0) }),
              resolved != home + "/.codex", resolved != home + "/.agents" else { return nil }
        return url.path
    }
}
