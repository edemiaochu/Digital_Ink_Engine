import XCTest
import CoreGraphics
import simd
@testable import InkCore

final class ViewportTests: XCTestCase {
    func testZoomKeepsAnchorPointStable() {
        var viewport = Viewport()
        let pageSize = CGSize(width: 1000, height: 1000)
        let viewSize = CGSize(width: 500, height: 500)
        let anchor = SIMD2<Float>(250, 250)
        let pageBefore = viewport.transform.pagePoint(fromView: anchor)

        viewport.zoom(by: 2, around: anchor, pageSize: pageSize, viewSize: viewSize)
        let pageAfter = viewport.transform.pagePoint(fromView: anchor)

        XCTAssertEqual(viewport.transform.scale, 2, accuracy: 0.0001)
        XCTAssertEqual(pageBefore.x, pageAfter.x, accuracy: 0.01)
        XCTAssertEqual(pageBefore.y, pageAfter.y, accuracy: 0.01)
    }

    func testScaleIsClamped() {
        var viewport = Viewport()
        viewport.zoom(
            by: 100,
            around: SIMD2<Float>(250, 250),
            pageSize: CGSize(width: 1000, height: 1000),
            viewSize: CGSize(width: 500, height: 500)
        )
        XCTAssertEqual(viewport.transform.scale, 8, accuracy: 0.0001)

        viewport.zoom(
            by: 0.0001,
            around: SIMD2<Float>(250, 250),
            pageSize: CGSize(width: 1000, height: 1000),
            viewSize: CGSize(width: 500, height: 500)
        )
        XCTAssertEqual(viewport.transform.scale, 0.25, accuracy: 0.0001)
    }

    func testPanIsClampedToPagePlusOneScreen() {
        var viewport = Viewport()
        let pageSize = CGSize(width: 1000, height: 1000)
        let viewSize = CGSize(width: 500, height: 500)

        viewport.pan(by: SIMD2<Float>(100_000, 100_000), pageSize: pageSize, viewSize: viewSize)
        XCTAssertEqual(viewport.transform.translation.x, 500, accuracy: 0.01)
        XCTAssertEqual(viewport.transform.translation.y, 500, accuracy: 0.01)

        viewport.pan(by: SIMD2<Float>(-100_000, -100_000), pageSize: pageSize, viewSize: viewSize)
        XCTAssertEqual(viewport.transform.translation.x, -1000, accuracy: 0.01)
        XCTAssertEqual(viewport.transform.translation.y, -1000, accuracy: 0.01)
    }

    func testInputMappingUsesViewportTransform() {
        var viewport = Viewport()
        let pageSize = CGSize(width: 1000, height: 1000)
        let viewSize = CGSize(width: 500, height: 500)
        viewport.zoom(by: 4, around: SIMD2<Float>(250, 250), pageSize: pageSize, viewSize: viewSize)

        let page = SIMD2<Float>(200, 300)
        let view = viewport.transform.viewPoint(fromPage: page)
        let restored = viewport.transform.pagePoint(fromView: view)
        XCTAssertEqual(restored.x, page.x, accuracy: 0.01)
        XCTAssertEqual(restored.y, page.y, accuracy: 0.01)
    }
}
