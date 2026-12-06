// Copyright 2026 Battery Limiter contributors
// SPDX-License-Identifier: GPL-3.0-only

// 最小 XCTest 垫片：仅用于本机（只有 CommandLineTools、无完整 Xcode）类型检查上游
// Tests/FirmwareLimitTests.swift。签名对齐真实 XCTest（throwing autoclosure、非 rethrows），
// 语义由上游 CI 的真 XCTest 负责。
@_exported import Foundation

open class XCTestCase: NSObject {
    public static var defaultTestSuite: XCTestSuite { XCTestSuite() }
    public override init() { super.init() }
}

public final class XCTestSuite: NSObject {
    public private(set) var testRun: XCTestResult?
    public func run() {}
}

public final class XCTestResult: NSObject {
    public var executionCount: Int { 0 }
    public var totalFailureCount: Int { 0 }
}

public func XCTAssertTrue(_ expression: @autoclosure () throws -> Bool, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertFalse(_ expression: @autoclosure () throws -> Bool, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertNil(_ expression: @autoclosure () throws -> Any?, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertNotNil(_ expression: @autoclosure () throws -> Any?, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertEqual<T: Equatable>(_ e1: @autoclosure () throws -> T, _ e2: @autoclosure () throws -> T, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {}
public func XCTAssertThrowsError<T>(_ expression: @autoclosure () throws -> T, _ message: String = "", file: StaticString = #filePath, line: UInt = #line, _ errorHandler: ((Error) -> Void)? = nil) {}
