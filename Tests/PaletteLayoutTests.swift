import XCTest

final class PaletteLayoutTests: XCTestCase {
    private let original = CGRect(x: 120, y: 55, width: 1404, height: 943)

    private func frame(_ count: Int, notice: Bool = false) -> CGRect {
        PaletteLayout(count: count, filtering: true, showsNotice: notice)
            .frame(from: original, preferredHeight: original.height)
    }

    func testSingleMatchUsesCompactHorizontalLayout() {
        let layout = PaletteLayout(count: 1, filtering: true, showsNotice: false)
        XCTAssertTrue(layout.single)
        XCTAssertLessThan(frame(1).height, frame(2).height)
        XCTAssertEqual(frame(1).maxY, original.maxY)
        XCTAssertEqual(frame(1).width, original.width)
        XCTAssertEqual(frame(1).minX, original.minX)
    }

    func testRowsAndPermissionNoticeFitWithoutMovingSearch() {
        XCTAssertEqual(frame(2), frame(4))
        XCTAssertGreaterThan(frame(5).height, frame(4).height)
        XCTAssertEqual(frame(5).maxY, original.maxY)
        XCTAssertEqual(frame(4, notice: true).height - frame(4).height, PaletteLayout.noticeHeight)
        XCTAssertLessThan(frame(0).height, frame(1).height)
        XCTAssertEqual(frame(70), original)
    }

    func testClearingFilterRestoresUserSizeEvenWithFewWindows() {
        let layout = PaletteLayout(count: 1, filtering: false, showsNotice: false)
        XCTAssertFalse(layout.single)
        XCTAssertEqual(layout.frame(from: frame(1), preferredHeight: original.height), original)
    }

    func testSingleResultNeverGrowsTallerThanTheGridRow() {
        let single = PaletteLayout(count: 1, filtering: true, showsNotice: false)
        let pair = PaletteLayout(count: 2, filtering: true, showsNotice: false)
        for width in [640, 900, 1404] {
            let frame = CGRect(x: 0, y: 0, width: width, height: 600)
            XCTAssertLessThan(single.frame(from: frame, preferredHeight: 600).height,
                              pair.frame(from: frame, preferredHeight: 600).height)
        }
    }

    func testCaptureMatchesAvailableSpaceInsideCells() {
        let thumbnail = PaletteLayout.thumbnailWidth(forPanelWidth: 900)
        XCTAssertEqual(thumbnail, 194)
    }
}
