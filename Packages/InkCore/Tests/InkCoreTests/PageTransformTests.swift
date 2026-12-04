import XCTest
@testable import InkCore

final class PageTransformTests: XCTestCase {
    func testRoundTripWithScaleAndTranslation() {
        let transform = PageTransform(scale: 2.5, translation: SIMD2<Float>(30, -12))
        let page = SIMD2<Float>(14.25, 88.5)

        let view = transform.viewPoint(fromPage: page)
        let restored = transform.pagePoint(fromView: view)

        XCTAssertEqual(restored.x, page.x, accuracy: 0.0001)
        XCTAssertEqual(restored.y, page.y, accuracy: 0.0001)
    }

    func testScaleIsClampedAwayFromZero() {
        let transform = PageTransform(scale: 0, translation: .zero)
        XCTAssertGreaterThan(transform.scale, 0)
    }
}
