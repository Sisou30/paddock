import CoreGraphics
import XCTest

/// Pinching a camera's picture: how far, and how far it can be moved.
final class ZoomTests: XCTestCase {
    func testTheScaleStaysBetweenTheWholePictureAndFourTimes() {
        XCTAssertEqual(Zoom.scale(0.4), 1)
        XCTAssertEqual(Zoom.scale(2.5), 2.5)
        XCTAssertEqual(Zoom.scale(9), 4)
    }

    func testAPictureCannotBeDraggedOffItsFrame() {
        let frame = CGSize(width: 400, height: 200)
        XCTAssertEqual(Zoom.offset(CGSize(width: 900, height: -900), scale: 2, in: frame), CGSize(width: 200, height: -100))
        XCTAssertEqual(Zoom.offset(CGSize(width: 50, height: 20), scale: 2, in: frame), CGSize(width: 50, height: 20))
        XCTAssertEqual(Zoom.offset(CGSize(width: 50, height: 20), scale: 1, in: frame), .zero)
    }
}
