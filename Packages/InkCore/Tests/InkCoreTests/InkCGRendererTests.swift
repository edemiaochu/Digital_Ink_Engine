import XCTest
import UIKit
@testable import InkCore

final class InkCGRendererTests: XCTestCase {
    func testDrawsVisibleStroke() throws {
        var stroke = InkStroke(brushID: "pen", color: .black, width: 6)
        stroke.append(InkPoint(x: 10, y: 10, timestamp: 0, pressure: 0.5, altitude: 1, azimuth: 0))
        stroke.append(InkPoint(x: 54, y: 54, timestamp: 0.1, pressure: 0.5, altitude: 1, azimuth: 0))
        stroke.finalize()

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format)
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            InkCGRenderer.draw(
                strokes: [stroke],
                activeStroke: nil,
                in: context.cgContext,
                transform: PageTransform()
            )
        }

        let cgImage = try XCTUnwrap(image.cgImage)
        let data = try XCTUnwrap(cgImage.dataProvider?.data)
        let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
        let bytesPerRow = cgImage.bytesPerRow
        let bytesPerPixel = cgImage.bitsPerPixel / 8

        var darkPixels = 0
        for y in 0..<cgImage.height {
            for x in 0..<cgImage.width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                let b = bytes[offset]
                let g = bytes[offset + 1]
                let r = bytes[offset + 2]
                if r < 200 || g < 200 || b < 200 {
                    darkPixels += 1
                }
            }
        }

        XCTAssertGreaterThan(darkPixels, 20, "Expected visible stroke pixels")
    }

    func testSinglePointDrawsDot() throws {
        var stroke = InkStroke(brushID: "pen", color: .black, width: 10)
        stroke.append(InkPoint(x: 32, y: 32, timestamp: 0, pressure: 0.5, altitude: 1, azimuth: 0))
        stroke.finalize()

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format)
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            InkCGRenderer.draw(
                strokes: [stroke],
                activeStroke: nil,
                in: context.cgContext,
                transform: PageTransform()
            )
        }

        let cgImage = try XCTUnwrap(image.cgImage)
        let data = try XCTUnwrap(cgImage.dataProvider?.data)
        let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
        let center = 32 * cgImage.bytesPerRow + 32 * (cgImage.bitsPerPixel / 8)
        XCTAssertLessThan(bytes[center], 100, "Center pixel should be dark")
    }
}
