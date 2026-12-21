import SwiftUI
import XCTest

final class FoldableLayoutTestsTemplate: XCTestCase {
    private let duoGeometry = FoldGeometry(
        hingeStatus: .fullyOpen,
        regions: [
            FoldRegion(isDivision: false, isActive: true, rect: CGRect(x: 866, y: 0, width: 85, height: 92))
        ],
        verticalBarEdge: .right,
        isLogicalBarEdge: false
    )

    func testPortraitTabletsAndDuoInnerStaySingleColumn() {
        XCTAssertFalse(FoldableBreakpoints.isTwoColumn(CGSize(width: 669, height: 951), horizontalInset: 85))
        XCTAssertFalse(FoldableBreakpoints.isTwoColumn(CGSize(width: 1024, height: 1366)))
        XCTAssertTrue(FoldableBreakpoints.isTwoColumn(CGSize(width: 951, height: 669), horizontalInset: 85))
        XCTAssertTrue(FoldableBreakpoints.isTwoColumn(CGSize(width: 1376, height: 1032)))
    }

    func testNavigationRailMatrix() {
        // iPhone Duo outer portrait -> rail on right strip
        XCTAssertEqual(
            FoldableBreakpoints.navigationRailEdge(
                for: CGSize(width: 466, height: 678),
                rightInset: 85,
                preferredEdge: duoGeometry.verticalBarEdge,
                hasFold: true
            ),
            .right
        )

        // iPhone Duo inner unfolded portrait -> bottom tab bar
        XCTAssertNil(
            FoldableBreakpoints.navigationRailEdge(
                for: CGSize(width: 669, height: 951),
                rightInset: 85,
                preferredEdge: duoGeometry.verticalBarEdge,
                hasFold: true
            )
        )

        // Slab iPhone landscape -> camera-free opposite rail
        XCTAssertEqual(
            FoldableBreakpoints.navigationRailEdge(
                for: CGSize(width: 852, height: 393),
                leftInset: 59,
                rightInset: 59,
                hasFold: false,
                cameraEdge: .right
            ),
            .left
        )
    }

    func testRTLLogicalBarEdgeFlips() {
        let logical = FoldGeometry(hingeStatus: .fullyOpen, verticalBarEdge: .right, isLogicalBarEdge: true)
        XCTAssertEqual(logical.verticalBarEdge(for: .leftToRight), .right)
        XCTAssertEqual(logical.verticalBarEdge(for: .rightToLeft), .left)
    }

    func testCenteredOcclusionIsRejected() {
        let bounds = CGRect(x: 0, y: 0, width: 393, height: 852)
        let dynamicIsland = CGRect(x: 133, y: 11, width: 126, height: 37)
        let rightCamera = CGRect(x: 340, y: 12, width: 40, height: 40)
        XCTAssertTrue(FoldableBreakpoints.isCenteredOcclusion(dynamicIsland, in: bounds))
        XCTAssertFalse(FoldableBreakpoints.isCenteredOcclusion(rightCamera, in: bounds))
    }

    func testPaneConfinementAndMinWidthGuard() {
        let book = FoldGeometry(
            hingeStatus: .partiallyOpen,
            regions: [
                FoldRegion(isDivision: true, isActive: true, rect: CGRect(x: 455, y: 0, width: 40, height: 669)),
                FoldRegion(isDivision: false, isActive: true, rect: CGRect(x: 900, y: 0, width: 40, height: 40)),
            ]
        )
        let confined = FoldableBreakpoints.resolvePaneConfinement(
            windowSize: CGSize(width: 951, height: 669),
            rightInset: 85,
            geometry: book
        )
        XCTAssertNotNil(confined)
        XCTAssertEqual(confined?.useRightPane, false)
        XCTAssertEqual(confined?.paneWidth, 455)

        let tooNarrow = FoldableBreakpoints.resolvePaneConfinement(
            windowSize: CGSize(width: 520, height: 800),
            rightInset: 85,
            geometry: FoldGeometry(
                hingeStatus: .partiallyOpen,
                regions: [FoldRegion(isDivision: true, isActive: true, rect: CGRect(x: 220, y: 0, width: 20, height: 800))]
            )
        )
        XCTAssertNil(tooNarrow)
    }

    @MainActor
    func testPaneGuideStaysOnTheSameSideInRTL() {
        let geometry = FoldGeometry(
            hingeStatus: .partiallyOpen,
            regions: [FoldRegion(isDivision: true, isActive: true, rect: CGRect(x: 455, y: 0, width: 40, height: 669))]
        )
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 951, height: 669))
            view.semanticContentAttribute = direction
            let helper = FoldablePaneLayoutHelper()
            helper.install(in: view)
            helper.update(in: view, geometry: geometry)
            view.layoutIfNeeded()
            XCTAssertEqual(helper.guide.layoutFrame, CGRect(x: 495, y: 0, width: 456, height: 669))
        }
    }

    func testSlabPhoneFilterAndCacheQuantization() {
        XCTAssertTrue(FoldableBreakpoints.isSlabPhone(CGSize(width: 440, height: 956)))
        XCTAssertFalse(FoldableBreakpoints.isSlabPhone(CGSize(width: 466, height: 678)))
        XCTAssertEqual(FoldableMotion.quantizedCacheExtent(logicalSize: 100, scale: 2, step: 64), 256)
        XCTAssertNil(FoldableMotion.quantizedCacheExtent(logicalSize: 0, scale: 2))
    }
}
