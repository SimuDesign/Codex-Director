import Foundation

/// A safe, non-path-bearing failure from reading Codex's project registry.
/// A missing registry is distinguished so a fresh installation can still
/// index global sources, while every other read/parse failure remains
/// unavailable rather than looking like a verified empty project list.
public enum CodexProjectRegistryReadError: Error, Sendable, Equatable {
    case notFound
    case unavailable
}

/// Reads the project tables Codex records in `~/.codex/config.toml`.
///
/// The reader deliberately implements only the bounded table-key grammar
/// used by Codex's `[projects."/absolute/path"]` registry. It does not parse
/// or retain configuration values. File bytes are read through the existing
/// descriptor-backed filesystem boundary and validated again before the
/// snapshot is returned.
public struct CodexProjectRegistryReader: Sendable {
    private static let maximumDocumentBytes = 1_048_576
    private let fileSystem: FileSystemClient

    public init(fileSystem: FileSystemClient = FileSystemClient()) {
        self.fileSystem = fileSystem
    }

    public func readRoots(from url: URL) -> Result<[ScanRoot], CodexProjectRegistryReadError> {
        // Codex configurations are commonly symlinked to a dotfiles-managed
        // file. Resolve only this explicitly configured URL, then constrain
        // the descriptor read to its resolved parent and verify that the
        // original URL still points to the same resolved file afterward.
        let resolvedURL = url.resolvingSymlinksInPath().standardizedFileURL
        let parent = resolvedURL.deletingLastPathComponent().standardizedFileURL
        switch fileSystem.readVerifiedData(resolvedURL, within: parent, maximumByteCount: Self.maximumDocumentBytes) {
        case .failure(.notFound):
            return .failure(.notFound)
        case .failure:
            return .failure(.unavailable)
        case .success(let document):
            guard fileSystem.validateDocumentRead(document, at: resolvedURL, within: parent),
                  url.resolvingSymlinksInPath().standardizedFileURL == resolvedURL,
                  let text = String(data: document.data, encoding: .utf8),
                  let paths = Self.projectPaths(in: text) else {
                return .failure(.unavailable)
            }
            return .success(paths.map { path in
                ScanRoot(
                    id: Self.stableProjectID(path),
                    url: URL(fileURLWithPath: path),
                    scope: .project,
                    kind: .projects
                )
            })
        }
    }

    /// Exposes the same validated snapshot to app composition for its initial
    /// configuration and capability-package project list.
    public func readProjectPaths(from url: URL) -> Result<[String], CodexProjectRegistryReadError> {
        readRoots(from: url).map { $0.map { $0.url.path } }
    }

    /// The project ID contract is intentionally identical to the historical
    /// AppContainer implementation: standardized path bytes hashed with FNV-1a.
    public static func stableProjectID(for path: String) -> String {
        stableProjectID(path)
    }

    private static func stableProjectID(_ path: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in URL(fileURLWithPath: path).standardizedFileURL.path.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return "project-\(String(format: "%016llx", hash))"
    }

    /// Returns project paths in source order. Valid, empty registries return
    /// an empty array; malformed project tables return nil.
    private static func projectPaths(in text: String) -> [String]? {
        var paths: [String] = []
        var seen = Set<String>()

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = uncommented(String(rawLine))
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let header = projectTableHeader(in: trimmed) else { continue }
            let path: String
            switch projectPath(in: header) {
            case .unrelated, .parent:
                continue
            case .malformed:
                return nil
            case .path(let value):
                path = value
            }
            guard path.hasPrefix("/"), !path.unicodeScalars.contains(where: isForbiddenPathScalar) else {
                return nil
            }
            let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
            guard seen.insert(standardized).inserted else { continue }
            paths.append(standardized)
        }
        return paths
    }

    /// Removes a TOML comment while respecting quoted text. An unterminated
    /// string on a table line will consequently fail the table-header parser.
    private static func uncommented(_ line: String) -> String {
        var result = String.UnicodeScalarView()
        var insideBasicString = false
        var escaped = false
        for scalar in line.unicodeScalars {
            if insideBasicString {
                result.append(scalar)
                if escaped {
                    escaped = false
                } else if scalar == "\\" {
                    escaped = true
                } else if scalar == "\"" {
                    insideBasicString = false
                }
            } else if scalar == "#" {
                break
            } else {
                result.append(scalar)
                if scalar == "\"" { insideBasicString = true }
            }
        }
        // An unmatched quote could still be multiline TOML in an unrelated
        // value. The reader only treats it as an error when it is a table key.
        return String(result)
    }

    /// Returns only candidate project table headers. Other TOML tables and
    /// multiline array values are outside this narrow registry reader.
    private static func projectTableHeader(in line: String) -> String? {
        guard line.hasPrefix("[") else { return nil }
        let isArrayTable = line.hasPrefix("[[")
        let content = String(line.dropFirst(isArrayTable ? 2 : 1))
        let scalars = Array(content.unicodeScalars)
        var index = 0
        skipWhitespace(scalars, &index)
        guard readBareKey(scalars, &index) == "projects" else { return nil }
        if isArrayTable { return "\u{0}malformed" }
        guard line.hasSuffix("]") else { return "\u{0}malformed" }
        return String(line.dropFirst().dropLast())
    }

    /// Parses either the parent `[projects]` table or a Codex project table.
    private enum ParsedProjectTable {
        case unrelated
        case parent
        case path(String)
        case malformed
    }

    private static func projectPath(in header: String) -> ParsedProjectTable {
        if header == "\u{0}malformed" { return .malformed }
        let scalars = Array(header.unicodeScalars)
        var index = 0
        skipWhitespace(scalars, &index)
        guard let first = readBareKey(scalars, &index) else { return .malformed }
        guard first == "projects" else { return .unrelated }
        skipWhitespace(scalars, &index)
        if index == scalars.count { return .parent }
        guard scalars[index] == "." else { return .malformed }
        index += 1
        skipWhitespace(scalars, &index)
        guard index < scalars.count, scalars[index] == "\"" else { return .malformed }
        index += 1

        var decoded = String.UnicodeScalarView()
        var terminated = false
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            if scalar == "\"" {
                terminated = true
                break
            }
            if scalar == "\\" {
                guard index < scalars.count else { return .malformed }
                let escape = scalars[index]
                index += 1
                switch escape {
                case "\"": decoded.append("\"")
                case "\\": decoded.append("\\")
                case "b": decoded.append("\u{0008}")
                case "t": decoded.append("\t")
                case "n": decoded.append("\n")
                case "f": decoded.append("\u{000C}")
                case "r": decoded.append("\r")
                case "u", "U":
                    let digits = escape == "u" ? 4 : 8
                    guard index + digits <= scalars.count else { return .malformed }
                    let hex = String(String.UnicodeScalarView(scalars[index..<(index + digits)]))
                    guard let value = UInt32(hex, radix: 16), let escapedScalar = UnicodeScalar(value) else { return .malformed }
                    decoded.append(escapedScalar)
                    index += digits
                default:
                    return .malformed
                }
            } else {
                decoded.append(scalar)
            }
        }
        guard terminated else { return .malformed }
        skipWhitespace(scalars, &index)
        guard index == scalars.count else { return .malformed }
        let path = String(decoded)
        guard !path.isEmpty else { return .malformed }
        return .path(path)
    }

    private static func readBareKey(_ scalars: [Unicode.Scalar], _ index: inout Int) -> String? {
        let start = index
        while index < scalars.count {
            let scalar = scalars[index]
            guard scalar.isASCII,
                  (scalar.value >= 65 && scalar.value <= 90)
                    || (scalar.value >= 97 && scalar.value <= 122)
                    || (scalar.value >= 48 && scalar.value <= 57)
                    || scalar == "_" || scalar == "-" else { break }
            index += 1
        }
        guard index > start else { return nil }
        return String(String.UnicodeScalarView(scalars[start..<index]))
    }

    private static func skipWhitespace(_ scalars: [Unicode.Scalar], _ index: inout Int) {
        while index < scalars.count && (scalars[index] == " " || scalars[index] == "\t") {
            index += 1
        }
    }

    private static func isForbiddenPathScalar(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value == 0 || scalar.value < 0x20 || scalar.value == 0x7f
    }
}
