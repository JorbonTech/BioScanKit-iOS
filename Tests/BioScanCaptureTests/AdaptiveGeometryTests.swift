import BioScanDesign
import BioScanCapture
import UIKit
import XCTest

final class AdaptiveGeometryTests: XCTestCase {
    func testWindowSizeBoundaries() {
        XCTAssertEqual(BioScanLayoutMode(size: CGSize(width: 620, height: 560)), .expanded)
        XCTAssertEqual(BioScanLayoutMode(size: CGSize(width: 619, height: 560)), .shortLandscape)
        XCTAssertEqual(BioScanLayoutMode(size: CGSize(width: 670, height: 559)), .shortLandscape)
        XCTAssertEqual(BioScanLayoutMode(size: CGSize(width: 669, height: 951)), .expanded)
        XCTAssertEqual(BioScanLayoutMode(size: CGSize(width: 466, height: 678)), .compact)
        XCTAssertEqual(BioScanLayoutMode(size: CGSize(width: 800, height: 0)), .compact)
    }

    func testOffCenterRectInEveryOrientation() {
        let rect = CGRect(x: 0.125, y: 0.25, width: 0.25, height: 0.125)
        let landscape = CGSize(width: 800, height: 400)
        let portrait = CGSize(width: 400, height: 800)
        let cases: [(UIImage.Orientation, CGSize, CGRect)] = [
            (.up, landscape, CGRect(x: 100, y: 100, width: 200, height: 50)),
            (.down, landscape, CGRect(x: 500, y: 250, width: 200, height: 50)),
            (.left, portrait, CGRect(x: 100, y: 500, width: 50, height: 200)),
            (.right, portrait, CGRect(x: 250, y: 100, width: 50, height: 200)),
            (.upMirrored, landscape, CGRect(x: 500, y: 100, width: 200, height: 50)),
            (.downMirrored, landscape, CGRect(x: 100, y: 250, width: 200, height: 50)),
            (.leftMirrored, portrait, CGRect(x: 100, y: 100, width: 50, height: 200)),
            (.rightMirrored, portrait, CGRect(x: 250, y: 500, width: 50, height: 200))
        ]
        for (orientation, size, expected) in cases {
            XCTAssertEqual(CropGeometry.uprightPixelRect(sensorRect: rect, orientation: orientation, imageSize: size),
                           expected, "orientation \(orientation.rawValue)")
        }
    }

    func testClipsAndRoundsOutward() {
        let size = CGSize(width: 101, height: 205)
        let result = CropGeometry.uprightPixelRect(
            sensorRect: CGRect(x: -0.25, y: 0.75, width: 0.5, height: 0.5), orientation: .up, imageSize: size
        )
        XCTAssertEqual(result, CGRect(x: 0, y: 153, width: 26, height: 52))
        for invalid in [CGRect.zero, .null, CGRect(x: 2, y: 0, width: 0.2, height: 0.5),
                        CGRect(x: CGFloat.nan, y: 0, width: 1, height: 1)] {
            XCTAssertNil(CropGeometry.uprightPixelRect(sensorRect: invalid, orientation: .up, imageSize: size))
        }
    }
}
