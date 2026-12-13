#if os(macOS) || os(Linux)
import Foundation
import XCTest

final class SwiftLintConfigurationTests: XCTestCase {
    func testLineLengthBoundaryAndCommentExemption() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // BSDNetworkingTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Repository root

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fixture = directory.appendingPathComponent("LineLengthFixture.swift")
        let lines = [
            codeLine(named: "belowLimit", length: 122),
            codeLine(named: "atLimit", length: 123),
            codeLine(named: "aboveLimit", length: 124),
            "// " + String(repeating: "x", count: 150),
            "let inlineComment = 0 // " + String(repeating: "x", count: 150),
        ]
        try (lines.joined(separator: "\n") + "\n").write(to: fixture, atomically: true, encoding: .utf8)

        let output = Pipe()
        let lint = Process()
        lint.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        lint.currentDirectoryURL = repository
        // Omit --strict so a warning cannot pass as an error.
        lint.arguments = [
            "swiftlint", "lint", "--config", repository.appendingPathComponent(".swiftlint.yml").path,
            "--only-rule", "line_length", "--reporter", "json", "--quiet", "--no-cache", fixture.path,
        ]
        lint.standardInput = FileHandle.nullDevice
        lint.standardOutput = output

        try lint.run()
        let report = output.fileHandleForReading.readDataToEndOfFile()
        lint.waitUntilExit()

        if lint.terminationReason == .exit && lint.terminationStatus == 127 {
            throw XCTSkip("SwiftLint is required for this test; CI installs it before running the suite.")
        }

        XCTAssertEqual(lint.terminationReason, .exit)
        XCTAssertNotEqual(lint.terminationStatus, 0, "Overlong code should fail linting.")
        let violations = try JSONDecoder().decode([LineLengthViolation].self, from: report)
        XCTAssertEqual(violations.sorted { $0.line < $1.line }, [
            LineLengthViolation(line: 3, severity: "Error"),
            LineLengthViolation(line: 5, severity: "Error"),
        ])
    }

    private func codeLine(named name: String, length: Int) -> String {
        let prefix = "let \(name) = \""
        let suffix = "\""
        return prefix + String(repeating: "x", count: length - prefix.count - suffix.count) + suffix
    }

    private struct LineLengthViolation: Decodable, Equatable {
        let line: Int
        let severity: String
    }
}
#endif
