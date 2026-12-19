import Foundation
import XCTest
@testable import DirectorCore

final class CodexDesktopProjectReadingTests: XCTestCase {
    private let home = URL(fileURLWithPath: "/Users/example")

    private static func response(_ paths: [String], cursor: String? = nil) throws -> Data {
        var result: [String: Any] = [
            "data": paths.map { ["roots": [["path": $0]], "name": "private name", "id": "private-id"] as [String: Any] }
                + [["roots": []] as [String: Any]]
        ]
        if let cursor { result["nextCursor"] = cursor }
        return try JSONSerialization.data(withJSONObject: ["id": 2, "result": result])
    }

    func testPagesDeduplicateAndRejectBroadRootsWithoutRetainingMetadata() async throws {
        let reader = CodexDesktopProjectReading(homeDirectory: home) { _, request, _, _ in
            let lines = request.split(separator: 0x0a)
            let messages = try lines.map { try JSONSerialization.jsonObject(with: Data($0)) as? [String: Any] }
            XCTAssertEqual(messages.compactMap { $0?["method"] as? String }, ["initialize", "initialized", "project/list"])
            let params = messages.last.flatMap { $0 }?["params"] as? [String: Any]
            if params?["cursor"] as? String == "page-2" {
                return try Self.response(["/Users/example/work/project", "/Users/example/work/second"])
            }
            return try Self.response(
                ["/Users/example/work/project", "/Users/example", "/", "/Users", "/System/Library", "../bad"],
                cursor: "page-2"
            )
        }
        let roots = try await reader.readRoots()
        XCTAssertEqual(roots.map { $0.url.path }, ["/Users/example/work/project", "/Users/example/work/second"])
        XCTAssertEqual(roots.map(\.id), roots.map { CodexProjectRegistryReader.stableProjectID(for: $0.url.path) })
    }

    func testPartialPagesAndRepeatedCursorFailClosed() async throws {
        let reader = CodexDesktopProjectReading(homeDirectory: home) { _, _, _, _ in
            try Self.response(["/Users/example/work/project"], cursor: "repeat")
        }
        do {
            _ = try await reader.readRoots()
            XCTFail("Repeated cursor must not return a partial inventory")
        } catch {
            XCTAssertEqual(error as? CodexDesktopProjectReadError, .invalidResponse)
        }
    }

    func testMalformedAndUnavailableAreNotEmpty() async throws {
        for data in [Data("{}".utf8), Data(#"{"error":{"code":-32601}}"#.utf8)] {
            let reader = CodexDesktopProjectReading(homeDirectory: home) { _, _, _, _ in data }
            do {
                _ = try await reader.readRoots()
                XCTFail("Invalid response must not be an empty inventory")
            } catch {
                XCTAssertEqual(error as? CodexDesktopProjectReadError, .invalidResponse)
            }
        }
        let missing = CodexDesktopProjectReading(executableURL: nil, homeDirectory: home)
        do {
            _ = try await missing.readRoots()
            XCTFail("Missing runtime must not be an empty inventory")
        } catch {
            XCTAssertEqual(error as? CodexDesktopProjectReadError, .unavailable)
        }
    }
}
