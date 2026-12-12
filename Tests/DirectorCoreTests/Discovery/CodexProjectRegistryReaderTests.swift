import XCTest
@testable import DirectorCore

final class CodexProjectRegistryReaderTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("codex-project-registry-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testAcceptsEmptyParentTableAndIgnoresUnrelatedArrayTableAndValues() throws {
        let directory = try temporaryDirectory()
        let registry = directory.appendingPathComponent("config.toml")
        try "[[plugins]]\nname = \"demo\"\nitems = [\"one\", \"two\"]\n[projects]\n".write(
            to: registry, atomically: true, encoding: .utf8
        )

        let result = CodexProjectRegistryReader().readRoots(from: registry)

        XCTAssertEqual(try result.get(), [])
    }

    func testReadsQuotedProjectPathsWithEscapesAndStableIDs() throws {
        let directory = try temporaryDirectory()
        let registry = directory.appendingPathComponent("config.toml")
        let path = "/tmp/Project \"Quoted\""
        let escaped = path.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        try "[projects.\"\(escaped)\"]\ntrust_level = \"trusted\"\n".write(
            to: registry, atomically: true, encoding: .utf8
        )

        let roots = try CodexProjectRegistryReader().readRoots(from: registry).get()

        XCTAssertEqual(roots.map(\.url.path), [path])
        XCTAssertEqual(roots.map(\.id), [CodexProjectRegistryReader.stableProjectID(for: path)])
        XCTAssertEqual(roots.first?.scope, .project)
        XCTAssertEqual(roots.first?.kind, .projects)
    }

    func testMalformedProjectTableIsUnavailableInsteadOfVerifiedEmpty() throws {
        let directory = try temporaryDirectory()
        let registry = directory.appendingPathComponent("config.toml")
        try "[projects.\"/tmp/broken\"\n".write(to: registry, atomically: true, encoding: .utf8)

        XCTAssertEqual(CodexProjectRegistryReader().readRoots(from: registry), .failure(.unavailable))
    }

    func testMissingFileHasDistinctResult() throws {
        let directory = try temporaryDirectory()
        let registry = directory.appendingPathComponent("config.toml")

        XCTAssertEqual(CodexProjectRegistryReader().readRoots(from: registry), .failure(.notFound))
    }

    func testReadsExplicitConfigSymlinkToExternalManagedFile() throws {
        let directory = try temporaryDirectory()
        let codexDirectory = directory.appendingPathComponent(".codex", isDirectory: true)
        let managedDirectory = directory.appendingPathComponent("managed-config", isDirectory: true)
        try FileManager.default.createDirectory(at: codexDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: managedDirectory, withIntermediateDirectories: true)
        let project = directory.appendingPathComponent("registered-project", isDirectory: true)
        let managedConfig = managedDirectory.appendingPathComponent("config.toml")
        try "[projects.\"\(project.path)\"]\n".write(to: managedConfig, atomically: true, encoding: .utf8)
        let configSymlink = codexDirectory.appendingPathComponent("config.toml")
        try FileManager.default.createSymbolicLink(at: configSymlink, withDestinationURL: managedConfig)

        let roots = try CodexProjectRegistryReader().readRoots(from: configSymlink).get()

        XCTAssertEqual(roots.map(\.url.standardizedFileURL.path), [project.standardizedFileURL.path])
        XCTAssertEqual(roots.first?.id, CodexProjectRegistryReader.stableProjectID(for: project.path))
    }
}
