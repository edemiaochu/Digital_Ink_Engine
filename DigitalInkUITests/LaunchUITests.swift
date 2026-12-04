import XCTest

final class LaunchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCanvasAppears() {
        let app = XCUIApplication()
        app.launch()

        let canvas = app.descendants(matching: .any)["canvasView"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "Canvas should be visible after launch")
    }
}
