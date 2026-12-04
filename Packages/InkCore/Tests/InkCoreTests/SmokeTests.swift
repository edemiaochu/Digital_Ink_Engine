import XCTest
@testable import InkCore

final class SmokeTests: XCTestCase {
    func testCoreLoads() {
        XCTAssertEqual(InkCore.version, 1)
    }
}
