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

        for identifier in ["recordButton", "replayButton", "clearButton", "brushButton", "filterButton", "filterSettingsButton", "metalButton", "benchmarksButton", "snapshotButton", "hudView"] {
            XCTAssertTrue(
                app.descendants(matching: .any)[identifier].firstMatch.waitForExistence(timeout: 5),
                "\(identifier) should exist"
            )
        }
    }
}
